# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_ceiling"

class ReceiverCeilingTest < Minitest::Test
  def test_nested_and_joint_producers
    g = Chain::Graph.new
    %w[a b].each { g.add(_1, :write, stop: :outside) }
    %w[c d e].each { g.add(_1, :return, stop: :receiver) }
    g.add("d", :return, source: "b")
    demands = { "c" => [["a"]], "d" => [["c"]], "e" => [[nil]] }
    f = Chain::ReceiverCeiling.frontier([[g, [], g.rows.keys, [], demands]])
    solver = Chain::ReceiverCeiling.new(f.ways)
    assert_equal [0, 1, 2], solver.ranges.take(3).map(&:gain)
    assert_equal Set["a", "c"], Chain::ReceiverCeiling.close(g, demands, ["a"])
    assert_equal Set["a", "b", "c", "d"], Chain::ReceiverCeiling.close(g, demands, %w[a b])
    assert_equal Set[[0, "a"], [0, "b"]], solver.selected(solver.ranges.last)
  end

  def test_split_decisions_replay_against_exhaustion
    keys = (0...9).to_a
    rng = Random.new(110)
    10.times do
      paths = keys.to_h { |id| [id, Array.new(2) { (keys - [id]).sample(2, random: rng).to_set }] }
      paths[10] = [keys.to_set]
      solver = Chain::ReceiverCeiling.new(paths)
      best = 0
      solver.ranges.each_with_index do |s, k|
        best = [best, keys.combination(k).map { solver.score(paths, _1.to_set) }.max].max
        assert_equal best, s.gain
        selected = solver.selected(s)
        assert_equal best, solver.score(paths, selected)
        assert_operator selected.size, :<=, k
      end
    end
  end
end
