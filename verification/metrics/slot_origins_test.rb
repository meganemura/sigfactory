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
      overlap: 1, lost: 1, only_before: 0, only_after: 0 }, inventory.compare(rules:, generated:, hand:))
    assert_raises(ArgumentError) { inventory.compare(rules:, generated:, hand: ["class Broken"]) }
  end
end
