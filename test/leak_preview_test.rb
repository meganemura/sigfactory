# frozen_string_literal: true

require "test_helper"
require "json"

# A preview must never turn a claim into a checked type, even when a
# generated signature or the handwritten declaration suggests agreement.
class LeakPreviewTest < Minitest::Test
  def example
    Dir.mktmpdir do |dir|
      files = {
        "desk.gemspec" => 'Gem::Specification.new { |s| s.name = "desk"; s.version = "1"; s.summary = "Desk"; s.authors = ["Desk"]; s.files = ["lib/desk.rb"] }',
        "lib/desk.rb" => "class Desk\n  def label(item) = item\nend\n",
        "sig/hand/desk.rbs" => "class Desk\n  def label: (Integer item) -> String\n  def total: () -> Integer\nend\n",
        "sig/hand/other.rbs" => "class Other\n  def total: () -> Integer\nend\n",
        "Steepfile" => "target :lib do\n  check 'lib'\n  signature 'sig'\nend\n",
        "config/sigfactory.rb" => "Sigfactory.infer_types = true\n"
      }
      files.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      yield dir
    end
  end

  def test_indirect_writer_calls_are_candidates_not_typed_or_untyped_arguments
    example do |dir|
      File.write(File.join(dir, "lib/desk.rb"), <<~RUBY)
        class Desk
          attr_accessor :label
        end
        d = Desk.new
        d.label ||= unknown
        d.label, y = unknown
        d.label &&= unknown
        d.label += unknown
        d.label = unknown
        d.other ||= unknown
      RUBY
      path = "sig/hand/desk.rbs"
      File.write(File.join(dir, path), "class Desk\n  attr_accessor label: String\nend\n")
      args = %w[assumed --leaks --json]
      status, out, err = Shop.sigfactory(dir, *args, "--preview", "#{path}:2")
      assert_equal 0, status, err
      preview = JSON.parse(out)
      refute preview.fetch("complete")
      store, reader, writer = preview.fetch("claims")
      assert_nil store.fetch("possible_calls")
      assert_nil reader.fetch("possible_calls")
      places = (5..8).map { "lib/desk.rb:#{_1}" }
      assert_equal places, writer.fetch("possible_calls")
      assert_equal ["lib/desk.rb:9"], writer.fetch("open")
      assert_equal 0, writer.fetch("typed_places")
      status, out, err = Shop.sigfactory(dir, *args)
      assert_equal 0, status, err
      rows = out.lines.map { JSON.parse(_1) }.select { _1.fetch("what").include?("whether this assignment calls") }
      assert_equal places, rows.map { _1.fetch("at") }.sort
      assert_equal ["unread"], rows.map { _1.fetch("kind") }.uniq
    end
  end

  def test_a_typed_assignment_does_not_hide_an_automatic_writer
    example do |dir|
      File.write(File.join(dir, "lib/desk.rb"), "class Desk\n  attr_accessor :label\n  def fill\n    @label = 'hello'\n  end\nend\n")
      path = "sig/hand/desk.rbs"
      File.write(File.join(dir, path), "class Desk\n  @label: String\n  def label=: (untyped) -> untyped\nend\n")
      args = ["assumed", "--leaks", "--preview", "#{path}:2"]
      status, out, err = Shop.sigfactory(dir, *args, "--json")
      assert_equal 0, status, err
      report = JSON.parse(out)
      refute report.fetch("complete")
      row = report.fetch("claims").fetch(0)
      assert_equal "unverified", row.fetch("status")
      assert_equal ["lib/desk.rb:2"], row.fetch("writer_sites")
      assert_empty row.fetch("open")
      assert_equal 1, row.fetch("typed_places")
      assert_includes Shop.sigfactory(dir, *args)[1], "check writer at lib/desk.rb:2"
    end
  end

  def test_an_accessor_has_separate_storage_reader_and_writer_evidence
    example do |dir|
      File.write(File.join(dir, "lib/desk.rb"), <<~RUBY)
        class Desk
          def fill
            @label = unknown
          end
          def label = unknown
          def label=(value); value; end
        end
        Desk.new.label = unknown
      RUBY
      path = "sig/hand/desk.rbs"
      File.write(File.join(dir, path), "class Desk\n  attr_accessor label: String\nend\n")
      args = %w[assumed --leaks --preview --json]
      status, out, err = Shop.sigfactory(dir, *args, "#{path}:2")
      assert_equal 0, status, err
      report = JSON.parse(out)
      refute report.fetch("complete")
      rows = report.fetch("claims")
      assert_equal ["@label of Desk", "reader Desk#label", "writer Desk#label="], rows.map { _1.fetch("subject") }
      assert_equal [3, 5, 8].map { ["lib/desk.rb:#{_1}"] }, rows.map { _1.fetch("open") }
      assert_equal ["unverified"], rows.map { _1.fetch("status") }.uniq

      File.write(File.join(dir, "lib/desk.rb"), "class Desk\n  def fill\n    @label = unknown\n  end\nend\n")
      status, out, err = Shop.sigfactory(dir, *args, path)
      assert_equal 0, status, err
      rows = JSON.parse(out).fetch("claims")
      assert_equal ["lib/desk.rb:3"], rows.first.fetch("open")
      assert_equal [[nil, nil], [nil, nil]], rows.drop(1).map { _1.values_at("open", "typed_places") }
    end
  end

  def test_only_existing_results_need_a_freshness_key
    example do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      reads = 0
      workspace.define_singleton_method(:decisions_key) do |_, _|
        reads += 1
        "current"
      end
      assert_nil workspace.kept_decisions(nil, nil)
      assert_equal 0, reads

      path = File.join(dir, Sigfactory::Workspace::RESULTS)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, JSON.generate(key: "stale"))
      assert_nil workspace.kept_decisions(nil, nil)
      assert_equal 1, reads
    end
  end

  def test_selected_claims_are_always_unverified
    example do |dir|
      status, out, err = Shop.sigfactory(dir, "assumed", "--leaks", "--preview", "--json", "sig/hand/desk.rbs:2")
      assert_equal 0, status, err
      assert_includes err, "Incomplete"
      report = JSON.parse(out)
      assert_equal false, report.fetch("complete")
      assert_empty report.fetch("unchecked_files")
      assert_includes report.fetch("notice"), "Incomplete"
      rows = report.fetch("claims")
      assert_equal %w[Integer String], rows.map { _1.fetch("type") }.sort
      assert_equal [["sig/hand/desk.rbs", 2, "unverified"]], rows.map { _1.values_at("path", "line", "status") }.uniq
      refute File.exist?(File.join(dir, ".sigfactory/results.json"))
      assert_empty Dir[File.join(dir, "sig/sigfactory/**/*.rbs")]
      status, out, err = Shop.sigfactory(dir, "assumed", "--leaks", "--preview")
      assert_equal 0, status, err
      assert_includes out.lines.first, "Incomplete"
      assert_includes out, "sig/hand/other.rbs:2:"
      status, _, err = Shop.sigfactory(dir, "assumed", "--leaks", "--preview", "sig/hand/desk.rbs:1")
      assert_equal 2, status
      assert_includes err, "No written type starts"
    end
  end

  def test_preview_validates_each_file_and_keeps_all_claims_on_a_repeated_line
    example do |dir|
      desk = "sig/hand/desk.rbs"
      other = "sig/hand/other.rbs"
      args = %w[assumed --leaks --preview --json]
      status, out, err = Shop.sigfactory(dir, *args, "#{desk}:2", "#{other}:2", "#{desk}:2")
      assert_equal 0, status, err
      report = JSON.parse(out)
      assert_equal false, report.fetch("complete")
      assert_equal [desk, desk, other], report.fetch("claims").map { _1.fetch("path") }

      status, _, err = Shop.sigfactory(dir, *args, "#{desk}:3", other, "#{other}:3", "#{other}:1")
      assert_equal 2, status
      assert_includes err, "No written type starts at #{other}:3"
    end
  end

  def test_result_and_storage_previews_keep_the_same_sites_and_coverage_as_a_mixed_preview
    example do |dir|
      path = "sig/hand/desk.rbs"
      File.write(File.join(dir, path), "class Desk\n  @raw: String\n  def total: () -> Integer\n  def label: (Integer item) -> String\nend\n")
      File.write(File.join(dir, "lib/desk.rb"), "class Desk\n  def total = unknown\n  def label(item)\n    @raw = unknown\n  end\nend\n")
      File.write(File.join(dir, "lib/broken.rb"), "def broken(\n")
      preview = lambda do |*paths|
        status, out, err = Shop.sigfactory(dir, "assumed", "--leaks", "--preview", "--json", *paths)
        assert_equal 0, status, err
        report = JSON.parse(out)
        assert_equal false, report.fetch("complete")
        assert_includes report.fetch("unchecked_files"), "lib/broken.rb"
        report.fetch("claims")
      end
      all = preview.call(path)
      [2, 3].each do |line|
        rows = preview.call("#{path}:#{line}")
        assert_equal all.select { _1.fetch("line") == line }, rows
        refute_empty rows.fetch(0).fetch("open")
      end
    end
  end

  def test_preview_lists_files_the_checker_could_not_read
    example do |dir|
      File.write(File.join(dir, "lib/broken.rb"), "def broken(\n")
      args = %w[assumed --leaks --preview sig/hand/desk.rbs:2]
      status, out, err = Shop.sigfactory(dir, *args, "--json")
      assert_equal 0, status, err
      report = JSON.parse(out)
      assert_equal false, report.fetch("complete")
      assert_equal ["lib/broken.rb"], report.fetch("unchecked_files")
      assert_includes report.fetch("notice"), "could not fully check 1 Ruby file"
      assert_includes err, "could not fully check 1 Ruby file"
      assert_equal ["unverified", "unverified"], report.fetch("claims").map { _1.fetch("status") }
      status, out, err = Shop.sigfactory(dir, *args)
      assert_equal 0, status, err
      assert_includes out, "Unchecked: lib/broken.rb"
      refute_includes out, "Unchecked: lib/desk.rb"
    end
  end

  def test_duplicate_methods_can_stop_checks_inside_typed_files
    example do |dir|
      generated = File.join(dir, "sig/sigfactory/desk.rbs")
      FileUtils.mkdir_p(File.dirname(generated))
      text = "class Desk\n  def label: (String item) -> Integer\nend\n"
      File.write(generated, text)
      File.write(File.join(dir, "lib/use.rb"), "Desk.new.label(1)\n")
      File.write(File.join(dir, "lib/other.rb"), "1 + 'wrong'\n")
      status, out, err = Shop.sigfactory(dir, "assumed", "--leaks", "--preview", "--json")
      assert_equal 0, status, err
      report = JSON.parse(out)
      assert_equal %w[lib/desk.rb lib/use.rb], report.fetch("unchecked_files")
      assert_includes err, "could not fully check 2 Ruby files"
      assert_equal false, report.fetch("complete")
      assert_equal text, File.read(generated)
    end
  end

  def test_no_selection_cannot_look_complete
    Dir.mktmpdir do |dir|
      status, out, = Shop.sigfactory(dir, "assumed", "--leaks", "--preview", "--json")
      assert_equal 0, status
      assert_equal false, JSON.parse(out).fetch("complete")
      assert_nil JSON.parse(out).fetch("unchecked_files")
      assert_empty JSON.parse(out).fetch("claims")
      [%w[--preview], %w[--roots --preview], %w[--leaks --preview missing.rbs]].each do |args|
        status, = Shop.sigfactory(dir, "assumed", *args)
        refute_equal 0, status
      end
    end
  end
end
