# frozen_string_literal: true

require "minitest/autorun"
require_relative "component_price"

class ComponentPriceTest < Minitest::Test
  def test_expanded_witnesses_and_option_to_skip
    rows = { a: [Set[:x]], b: [Set[:y]], c: [Set[:y]], d: [Set[:p, :q]], e: [Set[:d], Set[:p, :q]] }
    solver = Chain::ComponentPrice.new(rows)
    (1..5).each do |k|
      base, groups = solver.profile(k)
      assert_equal solver.ranges[k].gain, base.gain
      groups.each_value do |_, _, pool, separate|
        assert_operator pool.gain, :>=, separate.gain
        assert_operator separate.gain, :>=, base.gain
        [pool, separate].each { |s| assert_equal s.gain, solver.score(rows, solver.selected(s)) }
      end
    end
    _, groups = solver.profile(1)
    assert_equal [2, 2], groups[0].last(2).map(&:gain)
    assert_equal [5, 2], groups[3].last(2).map(&:gain)
  end
end
