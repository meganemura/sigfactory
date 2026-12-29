# frozen_string_literal: true

require "minitest/autorun"
require_relative "category_cut"

class CategoryCutTest < Minitest::Test
  def test_cycle_and_multiple_stops
    g = Chain::Graph.new
    g.add("a", :return, source: "b")
    g.add("a", :return, stop: :first)
    g.add("b", :return, source: "a")
    g.add("b", :return, stop: :second)
    g.add("c", :return, stop: :first)
    g.add("c", :return, stop: :second)
    model = Chain::CategoryCut.new([g])
    assert_equal [3, 2, 2, 1], model.costs
    model.costs.each_index { |mask| assert_equal 3 - model.costs[mask], model.replay(mask).sum }
  end

  def test_intersecting_cycles_require_different_solver
    g = Chain::Graph.new
    %w[a b].each do |key|
      g.add(key, :pass, source: "c")
      g.add("c", :pass, source: key)
    end
    assert_raises(RuntimeError) { Chain::CategoryCut.new([g]) }
  end
end
