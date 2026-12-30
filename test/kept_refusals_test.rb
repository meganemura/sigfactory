# frozen_string_literal: true

require "test_helper"

# What Steep said of a refused call is kept under .sigfactory/cache/, and
# stands only while nothing it was said about has changed. Each test plants
# an answer Steep would not give: a check that prints it took the kept one.
class KeptRefusalsTest < Minitest::Test
  STEEPFILE = "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n"
  # An invented gem of an RBS collection, as `rbs collection install` leaves it.
  SOURCE = <<~YAML
    source:
      type: git
      name: ruby/gem_rbs_collection
      revision: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
      remote: https://example.invalid/collection.git
      repo_dir: gems
  YAML
  RUBY = "class Probe\n  def use(box, given)\n    box.at(given).upcase\n  end\nend\n"
  BOX = "class Box\n  def at: (Integer) -> Integer\n        | (String) -> String\nend\n"
  LIBRARY = ".gem_rbs_collection/lantern_ledger/1.0/lantern_ledger.rbs"
  REFUSALS = Sigfactory::Workspace::REFUSALS

  # A scarp that weighs the other overloads itself asks Steep nothing, so
  # these tests take the way of one that does not.
  def setup
    skip "only scarp's project asks Steep" unless Sigfactory::ScarpProject.available?

    @weighs = Sigfactory::ScarpProject.every_overload_supported?
    weigh(false)
  end

  def teardown = (weigh(@weighs) unless @weighs.nil?)

  def weigh(value) = Sigfactory::ScarpProject.instance_variable_set(:@every_overload_supported, value)

  def app
    Dir.mktmpdir do |dir|
      { "Steepfile" => STEEPFILE, "app/probe.rb" => RUBY, "app/other.rb" => "class Other\nend\n", "sig/box.rbs" => BOX,
        "sig/probe.rbs" => "class Probe\n  def use: (Box box, untyped given) -> untyped\nend\nclass Other\nend\n",
        LIBRARY => "class LanternLedger\nend\n", ".gem_rbs_collection/lantern_ledger/1.0/.rbs_meta.yaml" => "name: lantern_ledger\nversion: '1.0'\n#{SOURCE}",
        "rbs_collection.yaml" => "sources: []\npath: .gem_rbs_collection\n",
        "rbs_collection.lock.yaml" => "---\npath: \".gem_rbs_collection\"\ngems:\n- name: lantern_ledger\n  version: '1.0'\n#{SOURCE.gsub(/^/, "  ")}" }.each { |path, text| Probe.write(dir, path, text) }
      yield dir
    end
  end

  def check(dir, paths = [])
    project = Sigfactory::Project.open(dir, refusals: File.join(dir, REFUSALS))
    yield project if block_given?
    project.diagnostics(paths).map { |row, _| "#{row.path}:#{row.line} #{row.id}" }
  end

  def kept(dir) = JSON.parse(File.read(File.join(dir, REFUSALS), encoding: "UTF-8"))

  # Says of the call that no other overload explains its refusal.
  def plant(dir)
    entries = kept(dir)
    assert_equal [[3, 18, "Ruby::NoMethod"]], entries.fetch("app/probe.rb").fetch("refusals")
    entries["app/probe.rb"]["refusals"] = []
    File.write(File.join(dir, REFUSALS), JSON.generate(entries))
  end

  # The project that asks Steep keeps the signatures between two checks and
  # hands on only what changed.
  def test_one_project_says_what_a_new_one_says_after_each_change_of_the_signatures
    app do |dir|
      project = Sigfactory::Project.new(dir)
      texts = { "app/probe.rb" => RUBY }
      box = File.join(dir, "sig/box.rbs")
      steps = [
        -> {},
        -> { File.write(box, BOX.sub("(String) -> String", "(String) -> Integer")) },
        -> { File.write(box, BOX) },
        -> { File.write(File.join(dir, "sig/more.rbs"), "class Integer\n  def upcase: () -> String\nend\n") },
        -> { File.delete(File.join(dir, "sig/more.rbs")) }
      ]
      said = steps.map do |step|
        step.call
        given = project.read_as(project).refused_by_choice(texts)
        assert_equal Sigfactory::Project.new(dir).refused_by_choice(texts), given
        given.fetch("app/probe.rb").size
      end
      assert_equal [1, 0, 1, 0, 1], said
    end
  end

  PLANTED = ["app/probe.rb:3 Ruby::NoMethod"].freeze

  def test_a_kept_answer_stands_until_something_it_was_said_about_changes
    app do |dir|
      assert_equal [], check(dir)
      plant(dir)
      # Another Ruby file says nothing about this one.
      Probe.write(dir, "app/other.rb", "class Other\n  # more\nend\n")
      assert_equal PLANTED, check(dir)

      { "sig/box.rbs" => "#{BOX}\n", LIBRARY => "class LanternLedger\n  def total: () -> Integer\nend\n",
        "Steepfile" => "#{STEEPFILE}# more\n", "app/probe.rb" => RUBY.sub("given)\n", "given) \n") }.each do |path, text|
        before = File.read(File.join(dir, path))
        Probe.write(dir, path, text)
        assert_equal [], check(dir), path
        Probe.write(dir, path, before)
        assert_equal [], check(dir)
        plant(dir)
        assert_equal PLANTED, check(dir)
      end

      # A note sigfactory adds from the facts is in the text Steep reads.
      assert_equal [], check(dir) { _1.unsaved_at("app/probe.rb" => { 2 => "::Probe" }) }
    end
  end

  # The other overload answers no upcase any more, so the refusal is right.
  def test_a_changed_signature_brings_a_refusal_back
    app do |dir|
      assert_equal [], check(dir)
      Probe.write(dir, "sig/box.rbs", BOX.sub("-> String", "-> Float"))
      assert_equal PLANTED, check(dir)
      assert_equal PLANTED, check(dir)
    end
  end

  def test_a_scarp_that_weighs_the_overloads_gives_the_same_with_no_steep
    skip "this scarp has no --every-overload" unless @weighs

    app do |dir|
      asked = check(dir)
      File.delete(File.join(dir, REFUSALS))
      weigh(true)
      assert_equal asked, check(dir)
      refute_path_exists File.join(dir, REFUSALS)
      Probe.write(dir, "sig/box.rbs", BOX.sub("-> String", "-> Float"))
      assert_equal PLANTED, check(dir)
    end
  end

  def test_a_file_that_is_gone_is_forgotten_and_one_not_asked_about_stays
    app do |dir|
      %w[second third].each { |name| Probe.write(dir, "app/#{name}.rb", RUBY) }
      assert_equal [], check(dir)
      File.delete(File.join(dir, "app/third.rb"))
      Probe.write(dir, "app/second.rb", "# more\n#{RUBY}")
      assert_equal [], check(dir, ["app/second.rb"])
      assert_equal %w[app/probe.rb app/second.rb], kept(dir).keys.sort
    end
  end

  def test_a_file_that_cannot_be_read_is_written_again
    app do |dir|
      ["{", "[]", '{"app/probe.rb":1}'].each do |text|
        Probe.write(dir, REFUSALS, text)
        assert_equal [], check(dir)
      end
      plant(dir)
      assert_equal PLANTED, check(dir)
      assert_equal "*\n", File.read(File.join(dir, ".sigfactory/cache/.gitignore"))
    end
  end
end
