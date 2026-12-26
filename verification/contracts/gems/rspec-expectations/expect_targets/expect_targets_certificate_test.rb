# frozen_string_literal: true

# The certificate checks the order and completeness of the observations.
require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "expect_targets"

class ExpectTargetsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::ExpectTargets::SEEN

  def test_certificate
    assert_certificate(
      "swapped targets" => { targets: SEEN.rotate },
      "missing error" => { targets: SEEN.take(3) },
      "wrong target" => { targets: ["Object", *SEEN.drop(1)] }
    ) do |targets: SEEN|
      certified("expect_targets", report: { "observations" => { "targets" => targets } }, signatures: "")
    end
  end
end
