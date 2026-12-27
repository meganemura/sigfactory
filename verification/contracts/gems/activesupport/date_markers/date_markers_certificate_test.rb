# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "date_markers"

class DateMarkersCertificateTest < Minitest::Test
  include Contracts::ContractCase

  GAVE = Contracts::DateMarkers::GAVE

  def test_all_five_literals_are_required
    assert_certificate(
      "different result" => { gave: GAVE.merge("Date#acts_like_date?" => false) },
      "missing marker" => { gave: GAVE.except("DateTime#acts_like_time?") },
      "extra marker" => { gave: GAVE.merge("Time#acts_like_date?" => true) }
    ) do |gave: GAVE|
      certified("date_markers", report: { "observations" => { "gave" => gave } }, signatures: "")
    end
  end
end
