# frozen_string_literal: true

# Lean holds the classes each reader gave to the ones the model gives for
# the type. Each change below makes one reader give another class, or
# nothing but nil, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "form_attributes"

class FormAttributesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  READS = Contracts::FormAttributes::READS

  def certify(**changed)
    certified("form_attributes", report: { "observations" => { "reads" => READS.merge(changed.transform_keys(&:to_s)) } }, signatures: "")
  end

  def test_lean_holds_the_classes_to_the_model_and_each_change_is_refused
    assert_certificate(
      "an integer reader that gave a String" => { integer: %w[Integer NilClass String] },
      "a float reader that gave nil alone" => { float: %w[NilClass] },
      "a decimal of a whole scale that gave a BigDecimal" => { "decimal, scale: 0": %w[BigDecimal NilClass] }
    ) { |**changed| certify(**changed) }
  end
end
