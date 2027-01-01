# frozen_string_literal: true

require "minitest/autorun"
require_relative "slot_origins"

class SlotOriginsTest < Minitest::Test
  def test_forwarded_positions_can_change_and_interfaces_count_once
    inventory = SlotOrigins.new("app/example.rb" => "class Example\n  def call(...) = super\nend")
    rules = ["class Example\n  def call: (String, Integer) -> _Reader\nend"]
    generated = ["class Example\n  def call: (String, key: Integer) -> _Reader\nend"]
    hand = ["class Unrelated\nend"]
    counts = inventory.compare(rules:, generated:, hand:)
    assert_equal 1, counts[:only_before]
    assert_equal 1, counts[:only_after]
    assert_equal 2, counts[:rules]
    assert_equal 1, counts[:indirect]
    assert_equal 0, counts[:lost]
    assert_equal counts[:total], counts.values_at(:rules, :direct, :indirect, :untyped).sum
  end

  def test_counts_each_final_place_once_even_when_the_same_place_is_written_twice
    inventory = SlotOrigins.new("app/example.rb" => <<~CODE)
      class Example
        def save(x)
          @x = x
        end
        def read = @x
        def other = nil
        def lost = nil
      end
    CODE
    rules = ["class Example\n  def save: (untyped) -> void\n  def lost: () -> String\nend"]
    hand = ["class Example\n  def save: (Integer) -> void\nend"]
    generated = ["class Example\n  def read: () -> Integer\n  @x: Integer\nend"]
    assert_equal({ total: 6, rules: 1, direct: 1, indirect: 2, untyped: 2,
      overlap: 1, lost: 1, only_before: 0, only_after: 0, missing_interfaces: 0, affected_places: 0 }, inventory.compare(rules:, generated:, hand:))
    assert_raises(ArgumentError) { inventory.compare(rules:, generated:, hand: ["class Broken"]) }
  end

  def test_missing_interfaces_are_counted_once_per_name_and_once_per_place
    inventory = SlotOrigins.new("app/example.rb" => "class Example\n  def call(x) = @x = x\nend")
    rules = ["module Sigfactory\n  interface _Needs_a\n  end\nend"]
    hand = [<<~RBS]
      class Example
        # ::Sigfactory::_Needs_comment
        def call: (Array[::Sigfactory::_Needs_a | ::Sigfactory::_Needs_b]) -> ::Sigfactory::_Needs_a
        @x: ::Sigfactory::_Needs_b?
        def unrelated: () -> ::Sigfactory::_Needs_other
      end
      module Other
        interface _Needs_a
        end
      end
    RBS
    counts = inventory.compare(rules:, generated: ["class Example\nend"], hand:)
    assert_equal [3, 3, 2, 3], counts.values_at(:total, :direct, :missing_interfaces, :affected_places)
    restored = inventory.compare(rules:, generated: rules, hand:)
    assert_equal [3, 1, 2], restored.values_at(:direct, :missing_interfaces, :affected_places)
    hand << "interface ::Sigfactory::_Needs_b\nend"
    complete = inventory.compare(rules:, generated: rules, hand:)
    assert_equal [3, 0, 0], complete.values_at(:direct, :missing_interfaces, :affected_places)
  end

  def test_overloads_share_one_warning_and_literals_are_not_type_references
    inventory = SlotOrigins.new("app/example.rb" => "class Example\n  def run(value) = value\nend")
    rules = ["class Example\n  def run: (Integer) -> Integer\nend"]
    hand = [<<~RBS]
      class Example
        def run: (value: ::Sigfactory::_Needs_absent) -> "::Sigfactory::_Needs_literal"
               | (::Sigfactory::_Needs_same) -> String
               | (::Sigfactory::_Needs_same) -> Symbol
      end
    RBS
    counts = inventory.compare(rules:, generated: ["class Example\nend"], hand:)
    assert_equal [1, 1, 1, 1], counts.values_at(:rules, :untyped, :missing_interfaces, :affected_places)
  end
end
