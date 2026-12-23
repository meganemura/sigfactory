# frozen_string_literal: true

# Lean holds the classes that the conformance saw to its model, and
# refuses a run that saw another one or none.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "plain_text"

class PlainTextCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def certify(classes) = certified("plain_text", report: { "observations" => { "classes" => classes } }, signatures: "")

  def test_lean_holds_the_class_to_the_model
    assert_equal [true, ""], certify(%w[String])
  end

  def test_each_other_class_is_refused
    [%w[NilClass String], %w[ActiveSupport::SafeBuffer], []].each do |classes|
      taken, printed = certify(classes)
      refute taken, classes.inspect
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
