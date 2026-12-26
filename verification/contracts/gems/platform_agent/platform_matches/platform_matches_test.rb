# frozen_string_literal: true

# The pipeline only checks the observation and writes nothing; another
# answer of the gem stops the run.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "platform_matches"
require_relative "../../../../pipeline/chain"

class PlatformMatchesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SOURCES = { "lib/platform_agent.rb" => { gem: "platform_agent-0.0.0", sha256: "a" * 64 } }.freeze
  SEEN = { matches: Contracts::PlatformMatches::SEEN }.freeze

  def test_the_pipeline_only_checks_the_observation
    text, report = written("platform_matches", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_equal 1, Contracts::PlatformMatches.probe(text, report.merge(written: true))
  end

  def test_another_answer_of_the_gem_stops_the_run
    assert_raises(RuntimeError) { written("platform_matches", text: BEFORE, sources: SOURCES, seen: SEEN.merge(matches: SEEN[:matches].merge("none" => "nil"))) }
  end
end
