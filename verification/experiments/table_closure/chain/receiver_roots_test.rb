# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_roots"

class ReceiverRootsTest < Minitest::Test
  def request(expr)
    scan = Chain::ReceiverRoots.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse("class Shop; def value; #{expr}; end; end").value)
    scan.build
    scan.receivers.fetch(scan.graph.rows.fetch("m:::Shop#value").first)
  end

  def test_root_depth_and_boundaries
    direct = request("@shop.value")
    assert_equal "v:::Shop@shop", direct.first
    assert_equal 0, direct.last
    nested = request("@shop.items.first.value")
    assert_equal direct.first, nested.first
    assert_equal 2, nested.last
    assert_nil request("@shop&.items.first.value").first
    assert_nil request("@shop.items { 1 }.first.value").first
  end

  def test_limit_does_not_change_input
    runs = [[nil, [], [], [], { a: [["b", "price", nil, nil, 1]] }]]
    assert_nil Chain::ReceiverRoots.limit(runs, 0).first.last[:a].first.first
    assert_equal "b", Chain::ReceiverRoots.limit(runs, 1).first.last[:a].first.first
  end
end
