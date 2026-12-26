# frozen_string_literal: true

# Lean holds the class each method gave in the conformance to its model of a
# zoned time, and refuses a run that saw another one.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "zoned_reads"

class ZonedReadsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CLASSES = Contracts::ZonedReads::CLASSES

  def certify(classes) = certified("zoned_reads", report: { "observations" => { "classes" => classes } }, signatures: "")

  def test_lean_holds_the_classes_to_the_model
    assert_equal [true, ""], certify(CLASSES)
  end

  def test_each_other_class_is_refused
    { "hour" => ["Rational"], "to_date" => ["DateTime"], "strftime" => %w[NilClass String], "past?" => ["NilClass"], "to_f" => [] }.each do |name, classes|
      taken, printed = certify(CLASSES.merge(name => classes))
      refute taken, name
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
