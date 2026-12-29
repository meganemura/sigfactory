# frozen_string_literal: true

require "minitest/autorun"
require_relative "barriers"

class BarriersTest < Minitest::Test
  def test_joint_support_and_cycle
    graph = Chain::Graph.new
    graph.add(:item, :read, stop: :receiver)
    graph.add(:price, :read, source: :item)
    graph.add(:price, :read, stop: :external)
    graph.add(:loop, :read, source: :loop)
    graph.add(:loop, :read, stop: :receiver)
    panel = Chain::Barriers.panel([graph])
    assert_equal({1 => 1, 2 => 1}, panel[:sizes])
    assert_equal [0, 1, 2], panel[:best].map(&:last)
    assert_equal 1, panel[:all].first[:lower]
    assert_equal 1, panel[:ceiling].first[:following]
  end

  def test_ceiling_against_all_grants_and_decisions
    keys = %i[item price]
    subsets = (0..2).flat_map { keys.combination(_1).to_a }
    16.times do |mask|
      subsets.each do |blocked|
        graph = Chain::Graph.new
        keys.each { graph.add(_1, :read, literal: "nil") }
        blocked.each { graph.add(_1, :read, stop: :receiver) }
        keys.product(keys).each_with_index { |(x, y), i| graph.add(x, :read, source: y) if mask[i] == 1 }
        exact = subsets.map do |grants|
          trial = Chain::Minimum.new(graph)
          trial.forced.subtract(grants)
          base = trial.close([])
          subsets.map { |seeds| (trial.close(seeds) - base - seeds).size }.max
        end.max
        assert_equal exact, Chain::Barriers.new(graph).dependency_ceiling[:following]
      end
    end
  end
end
