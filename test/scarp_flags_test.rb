# frozen_string_literal: true

require "test_helper"

# SIGFACTORY_SCARP_FLAGS turns on the flags of scarp that a user does not
# get: a name that scarp does not know stops the run, since its numbers
# would be kept as ones with the flag.
class ScarpFlagsTest < Minitest::Test
  Project = Sigfactory::ScarpProject

  # A scarp whose usage names these flags.
  def with_usage(*flags)
    own = Project.method(:flags)
    Project.define_singleton_method(:flags) { "usage: scarp check [#{flags.join("] [")}]" }
    yield
  ensure
    Project.define_singleton_method(:flags, own)
  end

  def test_nothing_is_on_unless_the_switch_asks
    with_usage("--split-arguments") do
      assert_equal [], Project.extensions(nil)
      assert_equal [], Project.extensions("")
    end
  end

  def test_all_is_each_flag_that_the_installed_scarp_knows
    with_usage("--with-fixes", "--split-arguments") { assert_equal %w[--split-arguments], Project.extensions("all") }
    with_usage("--with-fixes") { assert_equal [], Project.extensions("all") }
    with_usage(*Project::EXTENSIONS) { assert_equal Project::EXTENSIONS, Project.extensions("all") }
  end

  def test_a_list_turns_on_what_it_names
    with_usage(*Project::EXTENSIONS) { assert_equal %w[--narrow-ivars --split-arguments], Project.extensions("--narrow-ivars,--split-arguments") }
  end

  # What the runs of scarp are given, one run for each thing asked.
  def test_only_what_is_reported_reads_a_flag
    skip "scarp is not installed" unless Project.available?

    Dir.mktmpdir do |dir|
      { "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n", "app/one.rb" => "class One\nend\n", "sig/one.rbs" => "class One\nend\n" }.each { |path, text| Probe.write(dir, path, text) }
      project = Project.new(dir)
      project.instance_variable_set(:@extensions, ["--split-arguments"])
      ran = [] #: Array[Array[String]]
      own = project.method(:check_text)
      project.define_singleton_method(:check_text) { |changed, args| ran << (args & Project::EXTENSIONS) && own.call(changed, args) }
      project.exact_joins(true)
      project.results
      # The rounds decide the last types with the joins off again.
      project.exact_joins(false)
      project.diagnostics
      assert_equal [[], []], ran
      project.extended
      project.diagnostics
      assert_equal [[], [], ["--split-arguments"]], ran
    end
  end

  # `same` is typed after the rounds, where the joins are off again, and with
  # --narrow-values the check refuses the division there. The same goes for
  # a call that no overload takes for a whole union.
  def test_no_flag_moves_a_written_type
    skip "scarp is not installed" unless Project.available?

    source = <<~RUBY
      class Desk
        def same(x) = x
        def divide
          n = same(3)
          n / 0
        end
        def pick(c, y) = rand(c ? (y..y) : 3)
      end
    RUBY
    written = ["", "all"].map do |value|
      before = ENV.fetch("SIGFACTORY_SCARP_FLAGS", nil)
      ENV["SIGFACTORY_SCARP_FLAGS"] = value
      Dir.mktmpdir do |dir|
        { "desk.gemspec" => "Gem::Specification.new { |s| s.name = %(desk) }\n", "lib/desk.rb" => source,
          "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n", "config/sigfactory.rb" => "Sigfactory.infer_types = true\n" }.each { |path, text| Probe.write(dir, path, text) }
        status, _, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, err
        Dir.glob("sig/sigfactory/**/*.rbs", base: dir).sort.map { File.read(File.join(dir, _1)) }.join
      end
    ensure
      ENV["SIGFACTORY_SCARP_FLAGS"] = before
    end
    assert_includes written.first, "def same: [Value] (Value x)"
    assert_equal(*written)
  end

  def test_a_flag_that_scarp_does_not_know_stops
    with_usage("--split-arguments") do
      error = assert_raises(ArgumentError) { Project.extensions("--split-arguments,--narrow-ivars") }
      assert_equal "SIGFACTORY_SCARP_FLAGS names --narrow-ivars, which this scarp does not know; it knows --split-arguments", error.message
      assert_raises(ArgumentError) { Project.extensions("--split-argument") }
    end
  end
end
