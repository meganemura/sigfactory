# frozen_string_literal: true

# Lean holds what the conformance saw to its model of the bodies, and
# refuses a run that saw another class or another element kept.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "made_texts"

class MadeTextsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CLASSES = Contracts::MadeTexts::CLASSES
  KEPT = Contracts::MadeTexts::KEPT

  def certify(classes: CLASSES, kept: KEPT) = certified("made_texts", report: { "observations" => { "classes" => classes, "kept" => kept } }, signatures: "")

  def test_lean_holds_the_run_to_the_model
    assert_equal [true, ""], certify
  end

  def test_each_other_class_is_refused
    { "String#squish" => ["NilClass"], "Array#compact_blank" => ["Hash"], "Hash#compact_blank" => [], "String#inquiry" => ["String"] }.each do |name, classes|
      taken, printed = certify(classes: CLASSES.merge(name => classes))
      refute taken, name
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end

  def test_a_blank_element_that_stays_is_refused
    [[[true, true]], [[false, false]]].each do |pairs|
      taken, printed = certify(kept: KEPT.merge("Array#compact_blank" => pairs))
      refute taken, pairs.inspect
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
