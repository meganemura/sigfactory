# frozen_string_literal: true

require "minitest/autorun"
require_relative "helper_contract"

class HelperContractTest < Minitest::Test
  def test_shared_hypothesis
    helper = ["Devise::Controllers::Helpers", :current_shop]
    rows = { a: [helper, "::Shop", helper], b: [helper], c: [nil, helper, "::Item"] }
    assert_equal [[helper, "::Shop"]], Chain::HelperContract.hypotheses(rows)
    assert_empty Chain::HelperContract.hypotheses(b: [helper])
    assert_empty Chain::HelperContract.hypotheses(a: [helper, "::Shop", "::Item"])
    assert_empty Chain::HelperContract.hypotheses(a: [helper, "::Shop", ["Other", :current_shop]])
  end
end
