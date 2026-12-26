# frozen_string_literal: true

# A net gain can hide an argument that a handwritten result displaced.
require_relative "test_helper"
load File.expand_path("../bin/typing-loss", __dir__)

class TypingLossTest < Minitest::Test
  FILES = { "lib/item.rb" => <<~RUBY }.freeze
    class Item
      def price(n) = @amount = n
      def self.price = 1
      def title = "item"
    end
  RUBY
  BEFORE = { "sigfactory/item.rbs" => <<~RBS }.freeze
    class Item
      def price: (Integer n) -> untyped
      @amount: Integer
      def self.price: () -> Integer
      def title: () -> untyped
    end
  RBS

  def test_retry_keeps_nested_reopenings_that_prevent_restoration
    files = { "lib/item.rb" => "module Shop; class Item; def price(n) = n; end; end" }
    before = { "sigfactory/item.rbs" => "class Shop::Item\n  def price: (Integer) -> Integer\nend\n" }
    after = {
      "sigfactory/other.rbs" => "class Other\nend\n",
      "hand/item.rbs" => "class Shop::Item\n  def price: (untyped) -> Integer\nend\n"
    }
    rows = TypingLoss.report(files, before, after)[:newly_untyped]
    assert_equal 2, rows.fetch(0).fetch(:restoring_line).fetch(:line)
    after["sigfactory/again.rbs"] = "module Shop\n  class Item\n    def price: (untyped) -> Integer\n  end\nend\n"
    rows = TypingLoss.report(files, before, after)[:newly_untyped]
    assert_nil rows.fetch(0).fetch(:restoring_line)
  end

  def test_isolates_a_loss_despite_net_gain
    after = { "hand/item.rbs" => <<~RBS }
      # coût
      class Item
        def price: (untyped n) -> Integer
        @amount: Integer
        def self.price: () -> Integer
        def title: () -> String
      end
    RBS
    result = TypingLoss.report(FILES, BEFORE, after)
    assert_equal 2, result[:before]["untyped"]
    assert_equal 1, result[:after]["untyped"]
    assert_equal [{ subject: "Item#price", slot: ["place", 0],
                    restoring_line: { path: "sig/hand/item.rbs", line: 3, previous: "def price: (Integer n) -> untyped" } }],
                 result[:newly_untyped]
    assert_includes after.values.first, "(untyped n)"
  end

  def test_no_blame_for_a_lost_generated_result
    after = { "sigfactory/item.rbs" => BEFORE.values.first.sub("() -> Integer", "() -> untyped") }
    assert_equal [{ subject: "Item.price", slot: ["result"], restoring_line: nil }],
                 TypingLoss.report(FILES, BEFORE, after)[:newly_untyped]
  end

  def test_variable_and_no_changes
    after = { "hand/item.rbs" => BEFORE.values.first.sub("@amount: Integer", "@amount: untyped") }
    line = TypingLoss.report(FILES, BEFORE, after)[:newly_untyped].first
    assert_equal "Item @amount", line[:subject]
    assert_equal 3, line[:restoring_line][:line]
    assert_empty TypingLoss.report(FILES, BEFORE, BEFORE)[:newly_untyped]
  end
end
