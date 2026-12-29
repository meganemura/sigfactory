# frozen_string_literal: true

require "minitest/autorun"
require_relative "shared_cost"

class SharedCostTest < Minitest::Test
  def test_same_method_shares_a_review
    g = Chain::Graph.new
    g.add("v:::Shop@price", :write, stop: :external)
    %w[x y].each do |param|
      g.add("p:::Shop#sell(#{param})", :pass, source: "v:::Shop@price", requires: [:dispatch])
    end
    run = [g, [], g.rows.keys]
    local = Chain::LocalCost.new([run])
    shared = Chain::SharedCost.new([run])
    assert_equal [0, 0, 1, 2], local.curves.first
    assert_equal local.curves.first, Chain::SeparateCost.new([run]).curves.first
    exact, _, sets = shared.curves
    assert_equal [0, 0, 2], exact
    assert_equal exact, sets.map { shared.replay(_1) }
    assert_equal 4, Chain::SharedCost.new([run, run]).curves.first.index(4)
  end

  def test_nested_call_needs_both_methods
    g = Chain::Graph.new
    g.add("m:::Shop#sell", :return, stop: :external)
    g.add("p:::Shop#self.sell(x)", :pass, source: "m:::Shop#sell", requires: [:dispatch])
    f = Chain::SharedCost.new([[g, [], g.rows.keys]])
    assert_equal [0, 0, 0, 1], f.curves.first
    assert_equal 0, f.replay([[0, "m:::Shop#sell"], [0, "check:m:::Shop#sell"]])
    assert_equal 1, f.replay(f.curves.last.last)
  end
end
