# frozen_string_literal: true

# Lean takes a run in which each answer was the one of the model, and
# refuses each other one.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "validity"

class ValidityCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::Validity::SEEN

  def test_lean_takes_the_answers_and_refuses_each_change
    assert_certificate(
      "nil from a halted validation" => ["object with callbacks", "a halt", [nil, true]],
      "a valid record with an error" => ["record", "an error", [true, false]],
      "a record that forgets an error added after" => ["record", "an error after", [true, false]],
      "false where an around callback kept the block" => ["record", "no yield", [false, true]],
      "nil from invalid?" => ["object with callbacks", "no yield", [nil, nil]],
      "two answers that are the same" => ["object", "no error", [true, true]]
    ) do |kind = nil, call = nil, answers = nil|
      given = kind ? SEEN.merge(kind => SEEN.fetch(kind).merge(call => answers)) : SEEN
      certified("validity", report: { "observations" => { "given" => given } }, signatures: "")
    end
  end
end
