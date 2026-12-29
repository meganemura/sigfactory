# frozen_string_literal: true

require "minitest/autorun"
require_relative "core_paths"
require_relative "core_dependencies"

class CorePathsTest < Minitest::Test
  def test_small_subsets
    (1..3).each do |m|
      CorePaths.families(m) do |links|
        real, *others = CorePaths.build(m, links)
        best = (1..others.size).find do |k|
          others.combination(k).any? { |rows| CoreBound.survivors([real] + rows).positive? }
        end
        assert_equal CorePaths.minimum(links), best
      end
    end
  end

  def test_chain
    (1..18).each do |m|
      rows = CorePaths.build(m)
      assert_equal m + 8, rows.size - 1
      assert_equal 1, rows.flatten.count(7)
      assert CoreBound.minimal?(rows)
    end
    order = [0, 1, 2, 4, 3, 5, 6, 7, 8, 9]
    assert_equal CoreDependencies::WITNESS.map { |row| row.values_at(*order) }.sort, CorePaths.build(5).sort
  end

  def test_families
    (1..6).each do |m|
      histogram = CorePaths.measure(m)
      assert_equal m**m, histogram.values.sum
      assert_equal (1...m).reduce(1, :*), histogram[m + 8]
    end
    assert_raises(ArgumentError) { CorePaths.build(2, [0, nil]) }
  end
end
