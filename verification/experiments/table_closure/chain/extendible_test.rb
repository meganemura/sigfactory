# frozen_string_literal: true

require "minitest/autorun"
require_relative "extendible"

class ExtendibleTest < Minitest::Test
  def test_every_extendible_subset_is_covered
    f = Chain::Extendible.new([], false)
    f.ways.merge!(a: [Set[:b]], b: [Set[:a]], c: [Set[:x]], d: [Set[:c], Set[:x]])
    keys = %i[a b c x]
    subsets = (0..keys.size).flat_map { |k| keys.combination(k).map(&:to_set) }
    maximal = subsets.select { |s| f.score(f.ways, s) == 3 }
    plans = f.completions
    assert_equal [Set[:x, :a], Set[:x, :b]].to_set, plans.to_set
    subsets.each do |s|
      assert_equal maximal.any? { s.subset?(_1) }, plans.any? { s.subset?(_1) }
    end
  end

  def test_larger_deficit_is_rejected
    f = Chain::Extendible.new([], false)
    f.ways.merge!(a: [Set[:b]], b: [Set[:a]], c: [Set[:d]], d: [Set[:c]])
    assert_raises(RuntimeError) { f.completions }
  end
end
