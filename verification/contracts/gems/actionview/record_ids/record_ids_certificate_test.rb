# frozen_string_literal: true

# Lean takes a run in which each call gave a String, and refuses each
# other one.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "record_ids"

class RecordIdsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def test_lean_takes_the_strings_and_refuses_each_change
    assert_certificate("nil for a class" => { "a class" => "NilClass" }, "a Symbol for a new record" => { "a new record" => "Symbol" }) do |changed = {}|
      certified("record_ids", report: { "observations" => { "given" => Contracts::RecordIds::SEEN.merge(changed) } }, signatures: "")
    end
  end
end
