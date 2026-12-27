# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class ChangeTest < Minitest::Test
  def test_comparison_reads_old_sources_and_shares_only_ignored_context
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        assert system("git", "init", "-q")
        File.write(".gitignore", "runtime/\nsig/local.rbs\n")
        FileUtils.mkdir_p(%w[bin runtime sig/sigfactory])
        files = %w[bin/runner config.ru Rakefile lib.rb script.txt]
        files.each { File.write(_1, "raise 'old'\n") }
        File.write("sig/sigfactory/app.rbs", "class App\nend\n")
        File.write("deleted.yml", "n: <%= raise 'old' %>\n")
        File.write("edited.yaml", "item: !ruby/object:Item {}\n")
        File.write("plain.yml", "number: 1\n")
        assert system("git", "add", ".")
        assert system("git", "-c", "user.name=Example", "-c", "user.email=example@example.org", "-c", "commit.gpgsign=false", "commit", "-qm", "base")
        File.write("lib.rb", "raise 'new'\n")
        File.unlink("config.ru")
        File.unlink("deleted.yml")
        File.write("edited.yaml", "item: 0\n")
        File.write("sig/local.rbs", "class Local\nend\n")
        context = %w[sig/local.rbs script.txt lib.rb runtime/helper.rb added.rb untracked.rb]
        context.last(3).each { File.write(_1, "raise 'added'\n") }
        assert system("git", "add", "added.rb")

        Dir.mktmpdir do |target|
          Sigfactory::Change.since(root, "HEAD").copy_sources(root, target, context:)
          assert_equal "n: <%= raise 'old' %>\n", File.read(File.join(target, "deleted.yml"))
          assert_equal "item: !ruby/object:Item {}\n", File.read(File.join(target, "edited.yaml"))
          refute File.exist?(File.join(target, "plain.yml"))
          files.each { assert_equal "raise 'old'\n", File.read(File.join(target, _1)) }
          assert_equal "raise 'added'\n", File.read(File.join(target, "runtime/helper.rb"))
          refute File.exist?(File.join(target, "sig/local.rbs"))
          refute File.exist?(File.join(target, "added.rb"))
          refute File.exist?(File.join(target, "untracked.rb"))
        end
      end
    end
  end

  def test_a_singleton_method_does_not_read_an_instance_method_at_the_same_line
    Dir.mktmpdir do |root|
      source = File.join(File.realpath(root), "app.rb")
      File.write(source, "class App\n  class << self\n    def call = 2\n  end\nend\n")
      row = { class: true, objects: ["App"], itself: ["<App>"], methods: {},
              own: { call: [source, 3, "call"] }, writers: [], own_writers: [] }
      path = File.join(root, Sigfactory::Reading::LOOKUP)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, JSON.generate(modules: { App: row }, constants: [], later: [], others: [],
                                     values: {}, loaded: [source], compiled: []))
      Dir.mktmpdir do |target|
        copy = File.join(File.realpath(target), "app.rb")
        lookup = File.join(target, Sigfactory::Reading::LOOKUP)
        File.write(copy, "class App\n\n  def call = 1\n  def self.call = nil\nend\n")
        Sigfactory::Reading.copy_lookup(root, target)
        assert_nil Sigfactory::Reading::Classes.load(lookup).rows.fetch("App").own.fetch(:call)
        File.write(copy, "class App\n  class << self\n    def call = 1\n  end\nend\n")
        Sigfactory::Reading.copy_lookup(root, target)
        assert_equal [copy, 3, :call], Sigfactory::Reading::Classes.load(lookup).rows.fetch("App").own.fetch(:call)
      end
    end
  end

  def test_boot_locations_follow_the_copy_without_changing_external_paths
    Dir.mktmpdir do |root|
      source = File.join(File.realpath(root), "app.rb")
      File.write(source, "class App\n  def call = 1\nend\n")
      sibling = "#{File.realpath(root)}-other/lib.rb"
      library = File.join(File.realpath(root), "vendor/cache/sample/lib.rb")
      installed = File.join(File.realpath(root), "vendor/bundle/ruby/4.0.0/gems/sample/lib.rb")
      row = { class: true, objects: ["App"], itself: [], methods: { call: [source, 2, "call"], hidden: nil },
              own: { build: [sibling, 3, "build"], inherited: 0 }, writers: [], own_writers: [] }
      data = { modules: { App: row }, constants: [], later: [], others: [], values: { LABEL: [source, "String", false] },
               loaded: [source, sibling, library, installed], compiled: [source] }
      path = File.join(root, Sigfactory::Reading::LOOKUP)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, JSON.generate(data))
      Dir.mktmpdir do |target|
        File.write(File.join(target, "app.rb"), "class App\n  def call = 2\nend\n")
        Sigfactory::Reading.copy_lookup(root, target, libraries: ["vendor/cache/sample/"])
        classes = Sigfactory::Reading::Classes.load(File.join(target, Sigfactory::Reading::LOOKUP))
        copy = File.join(File.realpath(target), "app.rb")
        assert_equal [copy, sibling, library, installed], classes.loaded
        assert_equal [copy], classes.compiled
        assert_equal [copy, "String", false], classes.values.fetch("LABEL")
        assert_equal({ call: [copy, 2, :call], hidden: nil }, classes.rows.fetch("App").methods)
        assert_equal({ build: [sibling, 3, :build], inherited: 0 }, classes.rows.fetch("App").own)
        assert_equal JSON.generate(data), File.read(path)
        File.write(copy, "class Other\n  def call = 1\nend\n")
        Sigfactory::Reading.copy_lookup(root, target, libraries: ["vendor/cache/sample/"])
        moved = Sigfactory::Reading::Classes.load(File.join(target, Sigfactory::Reading::LOOKUP))
        assert_nil moved.rows.fetch("App").methods.fetch(:call)
      end
    end
  end
end
