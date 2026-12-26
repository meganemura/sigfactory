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

  def test_draft_cannot_use_a_stale_result_or_variable
    Dir.mktmpdir do |root|
      hand = "class Item\n  def self.price: () -> untyped\n  @amount: untyped\nend\n"
      original = BEFORE.merge("hand/item.rbs" => hand)
      original.each do |path, text|
        file = File.join(root, "sig", path)
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file, text)
      end
      draft = TypingLoss.draft_signatures(root)
      rows = TypingLoss.report(FILES, BEFORE, draft)[:newly_untyped]
      assert_equal({ "Item.price" => 2, "Item @amount" => 3 },
                   rows.to_h { [_1[:subject], _1.fetch(:restoring_line).fetch(:line)] })
      assert_includes draft.fetch("sigfactory/item.rbs"), "def price: (Integer n)"
      assert_equal original, TypingLoss.read(File.join(root, "sig"))
    end
  end
end
