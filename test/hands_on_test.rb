# frozen_string_literal: true

# HandsOn says of a def's text whether it leaves what super gets alone.

require_relative "test_helper"
require "sigfactory/hands_on"

class HandsOnTest < Minitest::Test
  def on?(source, keeps: false) = Sigfactory::HandsOn.on?("module Watched\n#{source}\nend\n", source[/def (\w+)/, 1], 2, keeps: keeps)

  def test_a_def_that_only_adds_to_what_it_hands_on
    [
      "def deserialize(job_data)\n  super\n  self.trace = job_data[\"trace\"]\nend",
      "def serialize\n  super.merge(\"trace\" => trace)\nend",
      "def initialize(*arguments, **kwargs)\n  super\n  @batch = current_batch\nend",
      "def initialize(...)\n  super\n  @batch = 1\nend",
      "def enqueue(options = {})\n  self.wait = options[:wait] if options.key?(:wait)\n  super\nend",
      "def perform_now\n  watched { super }\nend"
    ].each { assert on?(_1), _1 }
  end

  def test_a_library_may_keep_what_it_was_given
    kept = "def deserialize(job_data)\n  super\n  @data = job_data\n  self.trace = job_data[\"trace\"]\nend"
    refute on?(kept)
    assert on?(kept, keeps: true)
    assert on?("def deserialize(job_data)\n  super\n  self.trace = job_data[KEY]\nend", keeps: true)
    refute on?("def deserialize(job_data)\n  job_data[KEY] = 1\n  super\nend", keeps: true)
    refute on?("def deserialize(job_data)\n  $data = job_data\n  super\nend", keeps: true)
    refute on?("def deserialize(job_data)\n  clean(@data = job_data)\n  super\nend", keeps: true)
    refute on?("def deserialize(job_data)\n  @data = job_data.clear\n  super\nend", keeps: true)
  end

  def test_a_def_that_may_change_the_arguments
    [
      "def deserialize(job_data)\n  job_data[\"arguments\"] = []\n  super\nend",
      "def deserialize(job_data)\n  job_data.transform_values!(&:to_s)\n  super\nend",
      "def deserialize(job_data)\n  clean(job_data)\n  super\nend",
      "def deserialize(job_data)\n  job_data[key] = []\n  super\nend",
      "def deserialize(job_data)\n  data = job_data\n  data.clear\n  super\nend",
      "def deserialize(job_data)\n  job_data = {}\n  super\nend",
      "def initialize(*given)\n  given.map!(&:to_s)\n  super\nend",
      "def initialize(*given)\n  given[0] = 1\n  super\nend",
      "def initialize(*arguments)\n  arguments.pop\n  super\nend",
      "def initialize(*given)\n  super(*given.map(&:to_s))\nend",
      "def initialize(given)\n  super()\nend",
      "def perform_now\n  @arguments = []\n  super\nend",
      "def perform_now\n  self.arguments = []\n  super\nend",
      "def perform_now\n  run\nend",
      "def initialize(*given)\n  binding.local_variable_set(:given, [])\n  super\nend"
    ].each { refute on?(_1), _1 }
  end
end
