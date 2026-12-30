# frozen_string_literal: true

require "minitest/autorun"
require_relative "origin_flow"

class OriginFlowTest < Minitest::Test
  def solve(seed: true,missing: false)
    g = Chain::Graph.new
    g.add("a",:write,source: "b")
    g.add("b",:return,source: "a")
    g.add("b",:return,source: "p") if seed
    g.add("a",:write,stop: :external_call) if missing
    g.add("c",:return,source: "a")
    g.add("c",:return,literal: "nil")
    g.add("p",:pass,stop: :no_visible_call)
    g.add("q",:pass,source: "c")
    g.add("q",:gate,source: "review:shop")
    g.add("review:shop",:review,stop: :outside)
    inv = %w[a b c p q].to_h { |k| [k,[:untyped,nil]] }
    inv["p"] = [:typed,"::Shop"]
    model = Chain::ProductBaseline.new([g,inv.keys,[],Set["review:shop"],[]],inv)
    Chain::OriginFlow.new(model)
  end

  def test_product_anchor_and_fee
    known = solve.known
    assert_equal Set["::Shop","nil"],known.fetch("q").types
    assert_equal Set["p"],known.fetch("q").products
    assert_equal Set["review:shop"],known.fetch("q").decisions
    assert_empty known.fetch("c").decisions
  end

  def test_unknowns_survive_joins
    refute solve(seed: false).known.key?("q")
    state = solve(missing: true).states.fetch("q")
    assert_includes state.values,"::Shop"
    assert_includes state.unknown,:external_call
    refute state.known?
  end
end
