# frozen_string_literal: true

# The pipeline only checks the observation and writes nothing; another
# answer of the gem stops the run.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "safe_instances"
require_relative "../../../../pipeline/chain"

class SafeInstancesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SOURCES = { "lib/concurrent-ruby/concurrent/synchronization/safe_initialization.rb" => { gem: "concurrent-ruby-0.0.0", sha256: "a" * 64 } }.freeze
  SEEN = { instances: Contracts::SafeInstances::SEEN }.freeze

  def test_the_pipeline_only_checks_the_observation
    text, report = written("safe_instances", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_equal 1, Contracts::SafeInstances.probe(text, report.merge(written: true))
  end

  def test_another_answer_of_the_gem_stops_the_run
    assert_raises(RuntimeError) { written("safe_instances", text: BEFORE, sources: SOURCES, seen: SEEN.merge(instances: SEEN[:instances].merge("child" => false))) }
  end
end
