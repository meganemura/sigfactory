# frozen_string_literal: true

# Lean holds what the blocks got to its model of respond_to, and refuses
# another class and a collector that two calls share.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "format_collectors"

class FormatCollectorsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::FormatCollectors::SEEN

  def certify(**seen) = certified("format_collectors", report: { "observations" => SEEN.merge(seen).transform_keys(&:to_s) }, signatures: "")

  def test_lean_holds_the_calls_to_the_model
    assert_equal [true, ""], certify
  end

  def test_each_other_answer_is_refused
    [{ calls: SEEN.fetch(:calls).merge("variant" => "NilClass") }, { again: false }].each do |seen|
      taken, printed = certify(**seen)
      refute taken, seen.inspect
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
