# frozen_string_literal: true

# The pipeline only checks the observation and writes nothing; another
# answer of the gem stops the run.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "grammar_atoms"
require_relative "../../../../pipeline/chain"

class GrammarAtomsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  FILES = %w[lib/parslet.rb lib/parslet/atoms/dsl.rb lib/parslet/atoms/sequence.rb lib/parslet/atoms/alternative.rb].freeze
  SOURCES = FILES.to_h { [_1, { gem: "parslet-0.0.0", sha256: "a" * 64 }] }.freeze
  SEEN = Contracts::GrammarAtoms::SEEN

  def test_the_pipeline_only_checks_the_observation
    text, report = written("grammar_atoms", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_equal 3, Contracts::GrammarAtoms.probe(text, report.merge(written: true))
  end

  def test_another_answer_of_the_gem_stops_the_run
    assert_raises(RuntimeError) { written("grammar_atoms", text: BEFORE, sources: SOURCES, seen: SEEN.merge("on a text" => SEEN["on a text"].merge("maybe" => "Alternative"))) }
  end
end
