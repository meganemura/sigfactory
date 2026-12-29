# frozen_string_literal: true

require "minitest/autorun"
require_relative "consumer_anchors"

class ConsumerAnchorsTest < Minitest::Test
  def test_block_self_evidence_and_receiver_only_paths
    g = Chain::Graph.new
    g.add("price",:input,literal:"::Integer")
    g.add("price",:input,source:"total")
    g.add("total",:input,source:"price")
    g.add("cart",:input,source:"total")
    g.add("other",:input,source:"cart",requires:[:free_result])
    classify = ->(id) { Chain::ConsumerAnchors.new([g,g.rows.keys,nil,nil,[]]).classify(id) }
    assert_equal :unused,classify.call("cart")
    assert_equal :unanchored,classify.call("price")
    g.add("cart",:input,literal:"nil")
    assert_equal :nil_only,classify.call("price")
    g.add("total",:input,literal:"::String")
    assert_equal :single,classify.call("price")
    g.add("total",:input,literal:"::Integer")
    assert_equal :multiple,classify.call("price")
  end
end
