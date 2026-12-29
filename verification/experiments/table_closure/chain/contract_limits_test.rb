# frozen_string_literal: true

require "minitest/autorun"
require_relative "contract_limits"

class ContractLimitsTest < Minitest::Test
  def test_origin_requires_owner
    index = Chain::SignedInputs.new
    token = ->(name) { "external:" + JSON.generate([[name,false,"params"],nil]) }
    assert_equal :params, Chain::ContractLimits.origin(token.call("::ActionController::Base"),index)
    assert_equal :other, Chain::ContractLimits.origin(token.call("::Shop"),index)
  end
end
