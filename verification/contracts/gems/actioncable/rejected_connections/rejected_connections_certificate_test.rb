# frozen_string_literal: true

# Lean takes a run in which no call returned, and refuses each other one.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "rejected_connections"

class RejectedConnectionsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => { "ends" => Contracts::RejectedConnections::SEEN.merge(changed.transform_keys(&:to_s)) } }
  end

  def test_lean_takes_the_ends_and_refuses_each_change
    assert_certificate("a call that returned" => { with_a_logger: "returned" }) do |**changed|
      certified("rejected_connections", report: report(**changed), signatures: "")
    end
  end
end
