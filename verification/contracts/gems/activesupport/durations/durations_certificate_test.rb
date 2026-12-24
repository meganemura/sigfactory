# frozen_string_literal: true

# Lean holds the class each method gave in the conformance to its model of a
# length of time, and refuses a run that saw another one.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "durations"

class DurationsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CLASSES = Contracts::Durations::CLASSES
  FORWARDED = Contracts::Durations::SEEN.fetch(:forwarded)

  def certify(classes: CLASSES, forwarded: FORWARDED) = certified("durations", report: { "observations" => { "classes" => classes, "forwarded" => forwarded } }, signatures: "")

  def test_lean_holds_the_classes_to_the_model
    assert_equal [true, ""], certify
  end

  def test_each_other_class_is_refused
    { "Numeric#minutes" => ["Integer"], "ActiveSupport::Duration#*" => ["ActiveSupport::Duration", "Integer"], "ActiveSupport::Duration#ago" => %w[Time], "ActiveSupport::Duration#to_i" => [],
      "ActiveSupport::Duration#/" => ["Integer"] }.each do |name, classes|
      taken, printed = certify(classes: CLASSES.merge(name => classes))
      refute taken, name
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end

  def test_a_name_that_is_not_sent_on_is_refused
    FORWARDED.each_key do |key|
      taken, printed = certify(forwarded: FORWARDED.merge(key => false))
      refute taken, key
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
