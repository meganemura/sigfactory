# frozen_string_literal: true

require "minitest/autorun"
require_relative "unions"

class UnionsTest < Minitest::Test
  def setup
    scan = Chain::Contracts.new(:origin).initialize_mode([:branch])
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def label(a, b) = ready ? a.title : b.title
        def display = label(one, two)
        def price(x) = ready ? x.price_for : 1
      end
    RUBY
    scan.build
    @model = Chain::Unions.new(scan)
  end

  def test_open_and_closed
    id = "m:::Shop#label"
    a, b = @model.rows.fetch(id).first.to_a
    refute @model.resolve(id, a => Set["nil"])
    assert_equal Set["nil", "::String"], @model.resolve(id, a => Set["nil"], b => Set["::String"])
    assert_raises(RuntimeError) { @model.resolve(id, a => Set.new, b => Set["nil"]) }
    assert_equal({2 => 3}, @model.summary(1)[:maximum])
    assert_equal [0], @model.frontier(width: 1)
    assert_equal [0, 1, 2, 3], @model.frontier
  end

  def test_frontier_against_all_subsets
    keys = @model.rows.values.flat_map { _1.first.to_a }.uniq
    [1, 2].product([1, 2, 3, 4]).each do |cap, width|
      dp = @model.frontier(cap: cap, width: width)
      (0..keys.size).each do |budget|
        best = keys.combination(budget).map do |subset|
          values = subset.to_h { |key| [key, Set.new(Array.new(cap) { |i| [key, i] })] }
          @model.rows.keys.count do |id|
            tags = @model.resolve(id, values)
            tags && tags.size <= width
          end
        end.max
        assert_equal best, dp[budget] || dp.last
      end
    end
  end
end
