# frozen_string_literal: true

# Lean holds what each delivery gave to its model. Each change below makes
# a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "later_deliveries"

class LaterDeliveriesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  ENDINGS = Contracts::LaterDeliveries::ENDINGS

  def certify(endings: ENDINGS)
    certified("later_deliveries", report: { "observations" => { "endings" => endings } }, signatures: "")
  end

  def test_lean_holds_each_delivery_and_each_change_is_refused
    assert_certificate(
      "a refused job given back" => { endings: ENDINGS.merge("refused" => "job") },
      "a taken job that gave what the adapter gave" => { endings: ENDINGS.merge("taken" => "Symbol") },
      "a delivery with params that gave nil" => { endings: ENDINGS.merge("parameterized" => "NilClass") }
    ) { |**changed| certify(**changed) }
  end
end
