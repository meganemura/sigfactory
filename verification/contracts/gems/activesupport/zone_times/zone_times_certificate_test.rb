# frozen_string_literal: true

# Lean holds the zones the conformance read to its model of Time.zone, and
# refuses a run that read another one.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "zone_times"

class ZoneTimesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  ROWS = Contracts::ZoneTimes::ROWS

  def certify(rows) = certified("zone_times", report: { "observations" => { "zones" => rows } }, signatures: "")

  def test_lean_holds_the_zones_to_the_model
    assert_equal [true, ""], certify(ROWS)
  end

  def test_each_other_zone_is_refused
    { "own" => "UTC", "nil" => "Asia/Tokyo", "false" => "Asia/Tokyo", "default" => "Asia/Tokyo" }.each do |name, zone|
      taken, printed = certify(ROWS.merge(name => zone))
      refute taken, name
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
