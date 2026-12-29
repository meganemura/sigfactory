# frozen_string_literal: true

require "minitest/autorun"
require_relative "paired"

class PairedTest < Minitest::Test
  def test_complementary_arguments
    values = %w[nil false ::Integer ::String]
    sets = (1..4).flat_map { |n| values.combination(n).to_a }
    counts = Hash.new(0)
    sets.product(sets).each do |x, y|
      rows = x.product(["nil"]) + ["nil"].product(y)
      status, type = Paired.classify(rows)
      counts[status] += 1
      expected = x == y && x.size == 1 && Paired.truthy?(x.first)
      assert_equal expected, status == :extra
      next unless expected
      assert_equal [:extra, type], Paired.classify(rows + [[type, "::Other"]])
      assert_equal [:alternative], Paired.classify(rows + [["false", "nil"]])
    end
    assert_equal [3, 2, 220], counts.values_at(:forward, :extra, :alternative)
  end

  def test_keyword_pair_and_unknown_call
    counts = Hash.new(0)
    Paired.inventory(<<~SHOP, counts)
      class Shop
        def price(a: nil, b: nil) = a || b
        def first = price(a: 1)
        def second = price(b: 2)
      end
    SHOP
    assert_equal 1, counts[[:base, :extra]]
    assert_equal 1, counts[[:wide, :alternative]]
  end

  def test_all_relations
    values = { "nil" => nil, "false" => false, "::Integer" => 1, "::String" => "s" }
    universe = values.keys.product(values.keys)
    counts = Hash.new(0)
    (0..universe.size).each do |size|
      universe.combination(size) do |rows|
        oracle = rows.map { |a, b| values.key(values.fetch(a) || values.fetch(b)) }.uniq
        assert_equal oracle.sort, Paired.outputs(rows).sort
        answer, type = Paired.classify(rows)
        counts[answer] += 1
        counts[:over] += 1 if Paired.source_only(rows).sort != oracle.sort
        next unless answer == :extra
        counts[:lost] += 1 if Paired.source_only(rows).size > 1
        assert_equal [type], oracle
        assert_equal [:extra, type], Paired.classify(rows + [[type, "::Fresh"]])
        assert_equal [:alternative], Paired.classify(rows + [["nil", "::Fresh"]])
        assert_equal [:alternative], Paired.classify(rows.map(&:first).uniq.product(rows.map(&:last).uniq))
      end
    end
    assert_equal [48, 84, 65403, 1, 768, 48], counts.values_at(:forward, :extra, :alternative, :empty, :over, :lost)
  end
end
