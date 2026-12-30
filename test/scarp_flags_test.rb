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

  # What a run of scarp was given, with the rounds' joins or without.
  def given(exact_joins)
    Dir.mktmpdir do |dir|
      { "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n", "app/one.rb" => "class One\nend\n", "sig/one.rbs" => "class One\nend\n" }.each { |path, text| Probe.write(dir, path, text) }
      project = Project.new(dir)
      project.exact_joins(exact_joins)
      project.instance_variable_set(:@extensions, Project::EXTENSIONS)
      ran = [] #: Array[String]
      project.define_singleton_method(:check_text) { |_changed, args| ran.concat(args) && throw(:ran) }
      catch(:ran) { project.diagnostics([]) }
      ran & Project::EXTENSIONS
    end
  end

  def test_the_rounds_run_without_a_flag_that_only_reports
    skip "scarp is not installed" unless Project.available?

    assert_equal Project::EXTENSIONS, given(false)
    assert_equal Project::EXTENSIONS - Project::CHECK_ONLY, given(true)
  end

  def test_a_flag_that_scarp_does_not_know_stops
    with_usage("--split-arguments") do
      error = assert_raises(ArgumentError) { Project.extensions("--split-arguments,--narrow-ivars") }
      assert_equal "SIGFACTORY_SCARP_FLAGS names --narrow-ivars, which this scarp does not know; it knows --split-arguments", error.message
      assert_raises(ArgumentError) { Project.extensions("--split-argument") }
    end
  end
end
