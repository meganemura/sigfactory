# frozen_string_literal: true

# Lean holds what the conformance saw to its model of the words. Each
# change below takes one answer away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "grammar_atoms"

class GrammarAtomsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::GrammarAtoms::SEEN

  def certify(seen: SEEN)
    certified("grammar_atoms", report: { "observations" => seen }, signatures: "")
  end

  def test_lean_holds_each_answer_and_each_change_is_refused
    assert_certificate(
      "a sequence that nests in an alternative" => { seen: SEEN.merge("on a sequence" => SEEN["on a sequence"].merge(">>" => "Alternative")) },
      "a class the model does not know" => { seen: SEEN.merge("on a text" => SEEN["on a text"].merge("as" => "Label")) },
      "no answer for maybe" => { seen: SEEN.merge("on an alternative" => SEEN["on an alternative"].except("maybe")) }
    ) { |**changed| certify(**changed) }
  end
end
