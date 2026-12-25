# frozen_string_literal: true

# Lean holds the class each move gave in the conformance to its model of a
# moved time, and refuses a run that saw another one.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "moved_times"

class MovedTimesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CLASSES = Contracts::MovedTimes::CLASSES

  def certify(classes = CLASSES) = certified("moved_times", report: { "observations" => { "classes" => classes } }, signatures: "")

  def test_lean_holds_the_classes_to_the_model
    assert_equal [true, ""], certify
  end

  def test_each_other_class_is_refused
    { "Date#tomorrow" => %w[Time], "ActiveSupport::TimeWithZone#+" => %w[ActiveSupport::TimeWithZone Time], "Time#all_day" => %w[Range], "Date#all_day" => ["Range of Date"], "Time#quarter" => [] }.each do |method, classes|
      taken, printed = certify(CLASSES.merge(method => classes))
      refute taken, method
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
