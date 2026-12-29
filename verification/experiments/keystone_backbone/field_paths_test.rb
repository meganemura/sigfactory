# frozen_string_literal: true

require "minitest/autorun"
require_relative "field_paths"

class FieldPathsTest < Minitest::Test
  def shop(guard, change = "")
    source = <<~SHOP
      class Shop
        def price(a: nil, b: nil) = a || b
        def first
          #{guard}
          #{change}
          price(a: @item)
        end
        def second
          #{guard}
          price(b: @item)
        end
      end
    SHOP
    counts = Hash.new(0)
    FieldPaths.measure(source, counts)
    counts
  end

  def test_gate
    guard = "return if !(@item = lookup) || @item.invalid?"
    good = shop(guard)
    assert_equal 2, good[:guarded]
    assert_equal 1, good[[:nil_result, false]]
    assert_equal 1, good[:narrows]
    assert_equal 1, shop(guard, "@item = nil")[[:nil_result, true]]
    assert_equal 0, shop("return if skip || !(@item = lookup)")[:guarded]
    assert_equal 0, shop("return if (@item = lookup)&.! || skip")[:guarded]
  end

  def test_store_transitions
    values = { "nil" => nil, "false" => false, "::Integer" => 1, "::String" => "s" }
    rows = values.keys.product(values.keys)
    counts = Hash.new(0)
    (0..rows.size).each do |size|
      rows.combination(size) do |relation|
        reads = relation.filter_map { |before, after| after if Paired.truthy?(before) }.uniq
        pairs = reads.product(["nil"]) + ["nil"].product(reads)
        expected = relation.flat_map do |before, after|
          next [] unless values.fetch(before)
          v = values.fetch(after)
          [values.key(v || nil), values.key(nil || v)]
        end.uniq
        assert_equal expected.sort, Paired.outputs(pairs).sort
        status, label = Paired.classify(pairs)
        counts[status] += 1
        next unless status == :extra
        assert_equal [label], reads
        assert_equal [:extra, label], Paired.classify(pairs + [[label, "::Other"]])
        assert_equal [:alternative], Paired.classify(pairs + [["nil", "nil"]])
      end
    end
    assert_equal [768, 1536, 62976, 256], counts.values_at(:forward, :extra, :alternative, :empty)
  end
end
