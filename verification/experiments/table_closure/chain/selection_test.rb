# frozen_string_literal: true

require "minitest/autorun"
require_relative "selection"

class SelectionTest < Minitest::Test
  def test_all_three_vertex_graphs
    keys = [[0, :price], [0, :item], [0, :label]]
    512.times do |mask|
      options = keys.to_h { [_1, []] }
      keys.product(keys).each_with_index { |(x, y), i| options[x] << y if mask[i] == 1 }
      trial = Chain::Selection.new(options)
      [1, 2].each do |budget|
        result = trial.run(budget)
        exact = (0..budget).flat_map { keys.combination(_1).to_a }.map do |seeds|
          known = seeds.to_set
          3.times { options.each { |x, ys| known << x if ys.any? { known.include?(_1) } } }
          known.size - seeds.size
        end.max
        assert_operator result[:upper], :>=, exact
        assert_operator result[:any][:following], :<=, exact
        assert_operator result[:same][:following], :<=, result[:any][:following]
        assert_operator result[:all][:following], :<=, exact
        every = (0..budget).flat_map { keys.combination(_1).to_a }.map do |seeds|
          trial.expand(seeds, Set.new, true).size - seeds.size
        end.max
        assert_operator result[:every_upper], :>=, every
      end
    end
  end

  def test_overlapping_reach_sets
    random = Random.new(327)
    keys = 10.times.map { [0, _1] }
    30.times do
      inputs = keys.to_h { |x| [x, keys.select { |y| x.last > y.last && random.rand(4).zero? }] }
      trial = Chain::Selection.new(inputs)
      exact = (0..3).flat_map { keys.combination(_1).to_a }.map do |seeds|
        trial.expand(seeds, Set.new, false).size - seeds.size
      end.max
      (1..5).each { |threshold| assert_operator trial.dual(3, threshold), :>=, exact }
      assert_operator trial.goal(exact)[:lower], :<=, 3
    end
  end
end
