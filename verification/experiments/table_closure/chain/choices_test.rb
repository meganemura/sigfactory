# frozen_string_literal: true

require "minitest/autorun"
require_relative "choices"

class ChoicesTest < Minitest::Test
  def test_all_minimum_cost_maximizers
    rng = Random.new(95)
    40.times do
      f = Chain::Choices.new
      ids = (0..5).to_a
      9.times do |i|
        f.ways[i] = Array.new(2) { (ids - [i]).sample(rng.rand(1..3), random: rng).to_set }
      end
      bits, states = f.optimal
      seen = []
      (0..ids.size).each do |k|
        ids.combination(k) { |xs| seen << [f.score(f.ways, xs.to_set), xs] }
        gain, cost = seen.map { |n, xs| [n, -xs.size] }.max
        masks = seen.filter_map do |n, xs|
          xs.sum { bits.fetch(_1) } if n == gain && xs.size == -cost
        end
        expected = Chain::Choices::State.new(gain, masks.size, masks.reduce(:&), masks.reduce(:|))
        assert_equal [-cost, expected], states[k] || states.last
      end
    end
  end
end
