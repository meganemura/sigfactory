# frozen_string_literal: true

# Lean holds what the conformance saw to its model of retry and of the
# token check. Each change below takes one answer away, and Lean refuses
# it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "git_hub_responses"

class GitHubResponsesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::GitHubResponses::SEEN

  def certify(seen: SEEN)
    certified("git_hub_responses", report: { "observations" => seen }, signatures: "")
  end

  def test_lean_holds_each_request_and_each_change_is_refused
    assert_certificate(
      "a request that gave false" => { seen: SEEN.merge("requests" => SEEN["requests"].merge("get" => "false")) },
      "a request not seen" => { seen: SEEN.merge("requests" => SEEN["requests"].except("put")) },
      "a token check that gave true" => { seen: SEEN.merge("tokens" => SEEN["tokens"].merge("200" => "TrueClass")) },
      "a missing token that gave nil" => { seen: SEEN.merge("tokens" => SEEN["tokens"].merge("404" => "nil")) }
    ) { |**changed| certify(**changed) }
  end
end
