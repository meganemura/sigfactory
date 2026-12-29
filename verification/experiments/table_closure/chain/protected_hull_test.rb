# frozen_string_literal: true

require "minitest/autorun"
require_relative "protected_hull"

class ProtectedHullTest < Minitest::Test
  def test_vertices_skip_collinear_points_and_flat_tail
    curve = [0, 2, 4, 4, 6, 6].map { Chain::ReceiverCeiling::Witness.new(_1, 0) }
    assert_equal [0, 2, 4], Chain::ProtectedHull.vertices(curve)
  end

  def test_each_completed_batch_is_optimal
    f = Chain::ProtectedHull.new([], false)
    rows = { a: [Set[:x]], b: [Set[:x, :y]], c: [Set[:x, :y]], d: [Set[:z]] }
    sequence, ends = f.hull_order(rows)
    assert_equal [:x, :y, :z], sequence
    assert_equal [2, 3], ends
    ends.each do |k|
      best = sequence.combination(k).map { |s| f.score(rows, s.to_set) }.max
      assert_equal best, f.score(rows, sequence.take(k).to_set)
    end
  end
end
