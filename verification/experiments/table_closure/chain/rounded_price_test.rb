# frozen_string_literal: true

require "minitest/autorun"
require_relative "rounded_price"

class RoundedPriceTest < Minitest::Test
  def test_separate_rounding_against_all_subsets
    rows = {}
    2.times do |app|
      a, b, x, y, z = %i[slot result external review other].map { [app, _1] }
      rows[a] = [Set[x]]
      rows[b] = [Set[a, y], Set[x, y], Set[z]]
    end
    kind = ->(key) { key.last == :other ? :review : key.last }
    keys = rows.values.flatten.reduce(Set.new, :|).to_a
    subsets = (0..keys.size).flat_map { |n| keys.combination(n).map(&:to_set) }
    %i[slot external].product([2, 3], [0, 1, 3]).each do |fixed, width, slack|
      solver = Chain::RoundedPrice.new(rows, fixed, width, slack, &kind)
      table = solver.rounded
      (4-slack..4).each do |goal|
        expected = subsets.filter_map do |s|
          Chain::SeparatePacking.cost(s, fixed, width, local: true, &kind) if solver.score(rows, s) >= goal
        end.min
        (gain, _), (cost, bits) = table.select { |(g,_), _| g >= goal }.min_by { |_, v| v.first }
        inputs = solver.selected(Chain::ReceiverCeiling::Witness.new(gain, bits))
        assert_equal expected, cost
        assert_equal gain, solver.score(rows, inputs)
        assert_equal cost, Chain::SeparatePacking.cost(inputs, fixed, width, local: true, &kind)
      end
    end
  end
end
