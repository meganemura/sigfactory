# frozen_string_literal: true

require "minitest/autorun"
require_relative "prepaid"

class PrepaidTest < Minitest::Test
  def model
    g = Chain::Graph.new
    %w[x y].each { g.add(_1, :contract, stop: :outside) }
    g.add("a", :pass, source: "x")
    g.add("b", :pass, source: "a")
    g.add("b", :pass, source: "y")
    g.add("c", :pass, source: "b")
    Chain::Prepaid.new([[g, [], %w[a b c], Set["x", "y"], {}]])
  end

  def test_move_and_replay
    f = model
    x, y = f.contracts.to_a
    assert_equal 3, f.baseline_paths.size
    assert_equal 0, f.measure(Set.new, 1)[:base]
    assert_equal 1, f.measure(Set[x], 1)[:moved]
    assert_equal 2, f.measure(Set[x], 1)[:followers]
    assert_equal 3, f.measure(Set[x], 1)[:covered]
    assert_raises(RuntimeError) { f.project(Set[[0, "a"]]) }
    moved, residual = f.project(Set[x,y])
    assert_equal 3, moved.size
    assert_empty residual
    assert_equal 3, f.measure(Set[x, y], 1)[:covered]
    assert_equal 1, f.minimum_prepayment(1).first
  end
end
