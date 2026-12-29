# frozen_string_literal: true

require "minitest/autorun"
require_relative "call_overlap"

class CallOverlapTest < Minitest::Test
  def test_same_prefix_and_paid_evidence_required
    group = %w[a b c].map { |fee| [fee,fee,"slot",["size"]] }
    assert_equal [0,Set.new],Chain::CallOverlap.reuse([group],Set.new)
    assert_equal [1,Set["c"]],Chain::CallOverlap.reuse([group],Set["a","b"])
    group.last[2] = "other"
    assert_equal [0,Set.new],Chain::CallOverlap.reuse([group],Set["a","b"])
  end
end
