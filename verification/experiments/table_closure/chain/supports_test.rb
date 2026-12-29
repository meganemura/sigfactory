# frozen_string_literal: true

require "minitest/autorun"
require_relative "supports"

class SupportsTest < Minitest::Test
  def test_alternative_and_cycle
    g = Chain::Graph.new
    g.add(:a, :write, stop: :external)
    g.add(:b, :pass, source: :a)
    g.add(:c, :pass, source: :b)
    g.add(:d, :pass, source: :d)
    ways = Chain::Supports.solve(g, Set[:a, :b])
    assert_equal [Set[:b], Set[:a]], ways[:c]
    assert_empty ways[:d]
  end

  def test_greedy_trap
    f = Chain::Frontier.new
    f.ways[:x] = [Set[:a]]
    3.times { |i| f.ways[i] = [Set[:b, :c]] }
    exact, greedy = f.curves
    assert_equal [0, 1, 3, 4], exact
    assert_equal [0, 1], greedy
    assert_includes f.closed, [Set[:b, :c], 3, 3]
  end

  def test_every_budget_against_independent_exhaustion
    rng = Random.new(1682)
    50.times do
      ids = ("a".."g").to_a
      g = Chain::Graph.new
      ids.each do |id|
        ids.sample(rng.rand(1..2), random: rng).each { |x| g.add(id, :pass, source: x) }
      end
      f = Chain::Frontier.new
      f.add(0, g, [], ids, writers: false)
      exact, _, picks = f.curves
      best = 0
      (0..ids.size).each do |k|
        ids.combination(k) do |keys|
          actual = g.close(keys.to_h { [_1, "::Shop"] }).keys - keys
          assert_equal actual.size, f.score(f.ways, keys.map { [0, _1] }.to_set)
          best = [best, actual.size].max
        end
        assert_equal best, exact[k] || exact.last
        assert_operator (picks[k] || picks.last).size, :<=, k
      end
    end
  end

  def test_mixed_literal_is_preserved_in_replay
    g = Chain::Graph.new
    g.add("a", :write, stop: :external)
    g.add("b", :return, literal: "nil")
    %w[a b].each { |id| g.add("c", :pass, source: id) }
    f = Chain::Frontier.new
    run = [g, [], g.rows.keys]
    f.add(0, *run, writers: false, literals: true)
    assert_equal 1, f.baseline
    assert_equal({ 1 => { mixed: 1 } }, Chain::Replay.verify([run], f))
    assert_equal Set["nil", [:decision, "a"]], Chain::Replay.evaluate(g, ["a"]).fetch("c")
  end
end
