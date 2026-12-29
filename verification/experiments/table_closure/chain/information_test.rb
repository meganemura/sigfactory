# frozen_string_literal: true

require "minitest/autorun"
require_relative "information"

class InformationTest < Minitest::Test
  def test_check_with_conflicting_review
    sweep = Object.new
    def sweep.anchor = Set[:a]
    def sweep.scenarios = [:dispatch, :other]
    def sweep.frontier(cut = [])
      f = Chain::Choices.new
      key = cut.include?(:dispatch) ? :b : :a
      4.times { |i| f.ways[i] = [Set[key]] }
      f
    end
    info = Chain::Information.new(sweep)
    bounds = info.bounds
    assert_equal({ dispatch: 0, other: 2 }, bounds.transform_values(&:first))
    assert_equal 0, info.witness(:dispatch, bounds[:dispatch].last)[:upper]
    assert_raises(RuntimeError) { info.witness(:other, bounds[:dispatch].last) }
  end
end
