# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_limits"

class ReceiverLimitsTest < Minitest::Test
  def test_owner_matters
    assert_equal :other_external, Chain::ReceiverLimits.family('external:[["::Shop",false,"params"],null]')
    assert_equal :query, Chain::ReceiverLimits.family('external:[["::ActiveRecord::Querying",false,"joins"],null]')
  end

  def test_chain_still_blocks
    paths = Chain::ReceiverFlow.steps([nil,nil,nil,nil,nil,%w[a b]],{},Set[:query])
    output, = capture_io { Chain::ReceiverLimits.limits([[[:unknown,paths]]]) }
    assert_includes output, "mixed: 1"
    assert_includes output, "external_only: 0"
  end
end
