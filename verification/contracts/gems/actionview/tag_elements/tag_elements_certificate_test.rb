# frozen_string_literal: true

# Lean holds which calls of the conformance came back, and which called
# to_s, to the ways of the model. Each change below turns one answer
# round, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "tag_elements"

class TagElementsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::TagElements

  def certify(**changed)
    seen = CONTRACT::SEEN.to_h { |row, found| [row, found.merge(changed.fetch(row.to_sym, {}))] }
    certified("tag_elements", report: { "observations" => seen }, signatures: "")
  end

  def test_lean_holds_the_calls_to_the_model_and_each_change_is_refused
    assert_certificate(
      "an object that an element did not take" => { "element title plain": { "back" => false } },
      "an object that a custom element did not take under data" => { "custom under_data plain": { "back" => false } },
      "nil that was refused" => { "void class empty": { "back" => false } },
      "an object with none of the methods that was taken" => { "closing aria bare": { "back" => true } },
      "an attribute that was written without to_s" => { "element under_aria plain": { "to_s" => false } }
    ) { |**changed| certify(**changed) }
  end

  def test_a_call_the_conformance_did_not_make_stops_the_certificate
    assert_raises(KeyError) do
      certified("tag_elements", report: { "observations" => CONTRACT::SEEN.except("element title plain") }, signatures: "")
    end
  end
end
