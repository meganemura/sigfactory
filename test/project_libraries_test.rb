# frozen_string_literal: true

require "test_helper"

# A project that reads standard libraries its Steepfile does not name: the
# booted app says which ones it can call, and the Steepfile is written
# before the app is read.
class ProjectLibrariesTest < Minitest::Test
  RUBY = <<~RUBY
    JSON.parse("{}")
    Dir.mktmpdir
    JSON.prase("{}")
  RUBY

  def project(dir, steepfile)
    Probe.write(dir, "Steepfile", steepfile)
    Probe.write(dir, "lib/reader.rb", RUBY)
    Sigfactory::Project.open(dir)
  end

  def lines(project) = project.diagnostics.map { |diagnostic, _| "#{diagnostic.line}: #{diagnostic.message}" }

  def test_source_inventory_follows_the_loader_when_files_and_patterns_change
    Dir.mktmpdir do |dir|
      %w[lib/old/a.rb lib/ok.rb lib/.hidden.rb lib/.hidden/a.rb test/unit.rb lib/other.rbs].each do |path|
        Probe.write(dir, path, "")
      end
      FileUtils.mkdir_p(File.join(dir, "lib/folder.rb"))
      File.symlink("ok.rb", File.join(dir, "lib/link.rb"))
      File.symlink("lib", File.join(dir, "linked"))
      ['"lib"', '"lib", "test"', '"linked"', '"lib/**/*.rb"', '"lib/ok.rb"', '"."'].each do |paths|
        Probe.write(dir, "Steepfile", <<~RUBY)
          target :lib do
            check #{paths}
            ignore "lib/old"
          end
        RUBY
        project = Sigfactory::Project.new(dir)
        loader = Steep::Services::FileLoader.new(base_dir: Pathname(dir))
        target = project.instance_variable_get(:@steep).targets.first
        compare = lambda do
          expected = loader.each_path_in_patterns(target.source_pattern).select { target.possible_source_file?(_1) }
          assert_equal expected.map(&:to_s).uniq.sort, project.checked_files, paths
        end
        compare.call
        Probe.write(dir, "lib/nested/new.rb", "")
        compare.call
        File.delete(File.join(dir, "lib/nested/new.rb"))
        compare.call
      end
    end
  end

  def test_the_scarp_input_key_tracks_ruby_and_rake_files_only
    Dir.mktmpdir do |dir|
      paths = %w[root.rb lib/nested.rb tasks.rake lib/tasks/orders.rake Rakefile lib/Rakefile]
      others = %w[notes.txt lib/NotRakefile lib/Rakefile.old lib/.hidden.rb .hidden/x.rake]
      Probe.write(dir, "Steepfile", "target :app do\n  check #{(paths + others).map(&:inspect).join(', ')}\nend\n")
      project = Sigfactory::ScarpProject.new(dir)
      key = -> { project.send(:checked_inputs).last }
      empty = key.call
      others.each { |path| Probe.write(dir, path, "1\n") }
      assert_equal empty, key.call

      paths.each do |path|
        Probe.write(dir, path, "1\n")
        original = key.call
        refute_equal empty, original, path
        Probe.write(dir, path, "2\n")
        refute_equal original, key.call, path
        File.delete(File.join(dir, path))
        assert_equal empty, key.call, path
      end
    end
  end

  def test_signature_inventory_follows_the_loader_when_files_and_patterns_change
    Dir.mktmpdir do |dir|
      %w[sig/old/a.rbs sig/ok.rbs sig/.hidden.rbs sig/.hidden/a.rbs extra/v.rbs sig/other.rb].each do |path|
        Probe.write(dir, path, "")
      end
      FileUtils.mkdir_p(File.join(dir, "sig/folder.rbs"))
      File.symlink("ok.rbs", File.join(dir, "sig/link.rbs"))
      ['"sig"', '"sig", "extra"', '"sig/**/*.rbs"', '"."'].each do |paths|
        Probe.write(dir, "Steepfile", <<~RUBY)
          target :lib do
            signature #{paths}
            ignore_signature "sig/old"
            check "lib"
          end
        RUBY
        project = Sigfactory::ScarpProject.new(dir)
        loader = Steep::Services::FileLoader.new(base_dir: Pathname(dir))
        target = project.instance_variable_get(:@steep).targets.first
        compare = lambda do
          expected = loader.each_path_in_patterns(target.signature_pattern).map(&:to_s).uniq.sort
          assert_equal expected, project.send(:signature_files), paths
          assert_equal expected.reject { _1.start_with?("sig/") }, project.dependency_signatures, paths
        end
        compare.call
        Probe.write(dir, "sig/nested/new.rbs", "")
        compare.call
        File.delete(File.join(dir, "sig/nested/new.rbs"))
        compare.call
      end
    end
  end

  def test_the_checker_reads_the_libraries_named_beside_the_steepfiles_own
    Dir.mktmpdir do |dir|
      project = project(dir, "target :lib do\n  check \"lib\"\nend\n")
      assert_equal ["1: Cannot find the declaration of constant: `JSON`", "2: Type `singleton(::Dir)` does not have method `mktmpdir`", "3: Cannot find the declaration of constant: `JSON`"],
                   lines(project)

      project.reading(%w[json tmpdir])
      assert_equal %w[json tmpdir], project.added_libraries
      assert_equal ["3: Type `singleton(::JSON)` does not have method `prase`"], lines(project)
      assert_equal "target :lib do\n  check \"lib\"\nend\n", File.read(File.join(dir, "Steepfile"))

      # Each call starts from the Steepfile as it is written.
      project.reading(%w[tmpdir])
      assert_equal %w[tmpdir], project.added_libraries
      assert_equal ["1: Cannot find the declaration of constant: `JSON`", "3: Cannot find the declaration of constant: `JSON`"], lines(project)
    end
  end

  # Named twice, a library would be a line the Steepfile's reader has to
  # take care of, and the facts would be read again for nothing.
  def test_a_library_the_steepfile_names_is_not_named_again
    Dir.mktmpdir do |dir|
      project = project(dir, "target :lib do\n  library \"json\"\n  check \"lib\"\nend\n")
      assert_equal %w[json], project.read_libraries(%w[date json tmpdir])
      project.reading(%w[json tmpdir])
      assert_equal %w[tmpdir], project.added_libraries
      assert_equal %w[json tmpdir], project.read_libraries(%w[date json tmpdir])
      assert_equal ["3: Type `singleton(::JSON)` does not have method `prase`"], lines(project)
    end
  end

  def test_the_declarations_hold_what_the_libraries_declare
    Dir.mktmpdir do |dir|
      project = project(dir, "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      declared = -> { Sigfactory::Declarations.read(dir, project.libraries("sig/sigfactory/x.rbs")) }
      refute declared.call.declared?("JSON")
      project.reading(%w[json])
      assert declared.call.declared?("JSON")
    end
  end

  # The collection's lock names the standard libraries of the bundle, some
  # by signatures of its own, as it does logger: the same library from the
  # lock and from RBS is declared twice, and nothing loads.
  def test_a_target_that_uses_a_collection_gets_none
    Dir.mktmpdir do |dir|
      Shop::Collection.name_in(Shop.copy(dir))
      project = Sigfactory::Project.open(dir)
      project.reading(%w[json logger tmpdir])
      assert_equal [], project.added_libraries
    end
  end

  # The shop itself has no collection, so its one target gets each.
  def test_a_target_that_uses_no_collection_gets_each
    project = Sigfactory::Project.open(Shop::DIR)
    project.reading(%w[json logger tmpdir])
    assert_equal %w[json logger tmpdir], project.added_libraries
  end

  # What the lock names is read, whoever wrote the signatures.
  def test_a_library_a_collection_locks_is_read
    Shop::Collection.require!(self)
    Dir.mktmpdir do |dir|
      Shop::Collection.name_in(Shop.copy(dir))
      assert_equal %w[json logger], Sigfactory::Project.open(dir).read_libraries(%w[json logger zlib])
    end
  end
end
