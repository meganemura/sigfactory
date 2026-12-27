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

  def test_nested_losses_in_arguments_and_instance_variables
    files = { "lib/q.rb" => "class Q; def read(x, label:); @rows = x; end; end" }
    ["Array[String]", "Hash[Symbol, String]", "[Integer, String]", "{ a: Integer, b: String }", "Array[Array[String]]"].each do |type|
      source = "class Q\n  @rows: #{type}\n  def read: (#{type}, label: #{type}) -> void\nend\n"
      before = { "sigfactory/q.rbs" => source }
      after = { "hand/q.rbs" => source.gsub("String", "untyped") }
      losses = TypingLoss.report(files, before, after)[:newly_untyped]
      assert_equal %w[ivar key place], losses.map { _1[:slot].first }.sort, type
      assert_equal [2, 3, 3], losses.map { _1[:restoring_line][:line] }.sort
      assert_empty TypingLoss.report(files, after, after)[:newly_untyped]
    end
  end

  def test_losing_a_nested_result_uses_matching_positions_and_keys
    files = { "lib/q.rb" => "class Q; def read = []; end" }
    ["Array[String]", "Hash[Symbol, String]", "[Integer, String]", "{ a: Integer, b: String }",
     "Array[Array[String]]", "Array[String]?", "Hash[Symbol, Array[String?]]"].each do |type|
      source = "class Q\n  def read: () -> #{type}\nend\n"
      before = { "sigfactory/q.rbs" => source }
      after = { "hand/q.rbs" => source.sub("String", "untyped") }
      losses = TypingLoss.report(files, before, after)[:newly_untyped]
      assert_equal 1, losses.size, type
      assert_equal 2, losses.first[:restoring_line][:line]
      assert_empty TypingLoss.report(files, after, before)[:newly_untyped]
    end
  end

  def test_partial_types_inside_unordered_groups_and_functions
    files = { "lib/q.rb" => "class Q; def read = []; end" }
    source = ->(type) { { "sigfactory/q.rbs" => "class Q\n  def read: () -> (#{type})\nend\n" } }
    ["Array[String] | Array[Integer]", "Array[Integer] | Array[String]", "Array[String] & Object",
     "Hash[Symbol, Array[String] | nil]", "^(Integer) -> Array[String]", "^(String) -> Integer",
     "^(item: String) -> Integer"].each do |type|
      after = type.sub("String", "untyped")
      losses = TypingLoss.report(files, source.call(type), source.call(after))[:newly_untyped]
      assert_equal 1, losses.size, type
      assert_empty TypingLoss.report(files, source.call(after), source.call(type))[:newly_untyped]
    end
    arms = ["Array[untyped]", "Array[Integer]"]
    assert_empty TypingLoss.report(files, source.call(arms.join(" | ")), source.call(arms.reverse.join(" | ")))[:newly_untyped]
  end

  def test_partial_overload_losses_are_independent_of_order
    files = { "lib/q.rb" => "class Q; def read(x) = x; end" }
    arms = ["(Integer) -> Integer", "(String) -> String"]
    signatures = ->(types) { "class Q\n  def read: #{types.join(' | ')}\nend\n" }
    arms.permutation.each do |prior|
      before = { "sigfactory/q.rbs" => signatures.call(prior) }
      arms.permutation.each do |current|
        [nil, "Integer", "String"].each do |lost|
          written = current.map { |arm| lost ? arm.sub("-> #{lost}", "-> untyped") : arm }
          after = { "hand/q.rbs" => signatures.call(written) }
          rows = TypingLoss.report(files, before, after)[:newly_untyped]
          assert_equal lost ? 1 : 0, rows.size
          next unless lost

          assert_equal ["result", "(#{lost}) -> untyped"], rows.first[:slot]
          assert_equal 2, rows.first[:restoring_line][:line]
          assert_empty TypingLoss.report(files, after, after)[:newly_untyped]
        end
      end
    end
  end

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

  def test_shared_draft_loses_both_results
    Dir.mktmpdir do |root|
      files = { "lib/a.rb" => "class A; def f = 1; def self.f = 2; def keep = 3; end" }
      generated = "class A\n  def f: () -> Integer\n  def self.f: () -> Integer\n  def keep: () -> Integer\nend\n"
      before = { "sigfactory/a.rbs" => generated }
      FileUtils.mkdir_p(File.join(root, "sig/sigfactory"))
      File.write(File.join(root, "sig/sigfactory/a.rbs"), generated)
      File.write(File.join(root, "sig/a.rbs"), "class A\n  def self?.f: () -> untyped\nend\n")
      rows = TypingLoss.report(files, before, TypingLoss.draft_signatures(root))[:newly_untyped]
      assert_equal %w[A#f A.f], rows.map { _1[:subject] }.sort
      assert_equal [2, 2], rows.map { _1.fetch(:restoring_line).fetch(:line) }
    end
  end
end
