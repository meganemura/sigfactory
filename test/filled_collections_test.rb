# frozen_string_literal: true

# Exercise the syntax proof separately from the checker. The probes check
# element reads, while these tests also check the collection's own type.
require "test_helper"
require "hegel"
require "sigfactory/doubts/collection_flow"

class FilledCollectionsTest < Minitest::Test
  include Hegel::Syntax::Methods

  SEED = <<~'RUBY'
    class Basket
      def initialize
        @items = []
      end
      def fill
        @items << 1
        @items.push("ready")
        nil
      end
      def sample = @items.last
    end
  RUBY

  def filled(text, extra: "", exposed: {})
    texts = { "basket.rb" => text, "extra.rb" => extra }
    code = Sigfactory::Assigned::Code.new(texts)
    flow = Sigfactory::CollectionFlow.new(code, exposed)
    flow.filled(code, texts, exposed)
  end

  def test_a_literal_key_and_value_are_separate_unions
    text = SEED.sub("[]", "{}").sub("@items << 1", '@items["id"] = 1')
               .sub('@items.push("ready")', '@items[2] = "ready"').sub("@items.last", "@items[2]")
    assert_equal({ ["basket.rb", 3, "::Basket", "@items"] => "::Hash[::Integer | ::String, ::Integer | ::String]" }, filled(text))
    assert_empty filled(text.sub("[2] =", "[key] ="))
    assert_empty filled(text.sub('= "ready"', "= payload"))
    assert_empty filled(text.sub('= "ready"', "= []"))
  end

  def test_duplicate_stores_and_order_do_not_change_the_union
    Hegel.test(test_cases: 30, seed: 23) do |tc|
      choices = { "1" => "::Integer", '"text"' => "::String", ":small" => "::Symbol" }
      stores = tc.draw(arrays(sampled_from(choices.keys), min_size: 1, max_size: 6))
      expected = stores.map { choices.fetch(_1) }.uniq.sort.join(" | ")
      [stores, stores.reverse + stores].each do |values|
        text = SEED.sub(/    @items << 1.*?\n    nil/m, values.map { "    @items.append(#{_1})" }.join("\n") + "\n    nil")
        assert_equal ["::Array[#{expected}]"], filled(text).values
      end
    end
  end

  def test_unsettled_mutation_and_escape_keep_the_assignment_open
    [
      "@items << value", "@items.push(*batch)", "@items.concat(other)",
      "copy = @items", "yield @items", "@items = []", "return @items",
      "@items.send(:push, :extra)", "@items[0] = 1", "publish(@items)",
      "@items.each { |item| consume(item) }", "@items << []"
    ].each { |line| assert_empty filled(SEED.sub("@items << 1", line)), line }
    assert_empty filled(SEED.sub("    nil", ""))
    assert_empty filled(SEED.sub("@items.last", "@items"))
    assert_empty filled(SEED.sub("def sample", "attr_reader :items; def sample"))
    assert_empty filled(SEED, exposed: { "::Basket" => Set["@items"] })
    assert_empty filled(SEED, extra: "class Cart < Basket; end")
    assert_empty filled(SEED, extra: "class << box; attr_reader :items; end")
    assert_empty filled(SEED, extra: "box.class.attr_accessor(name)")
    assert_empty filled(SEED, extra: "Class.new(Basket) { attr_reader :items }")
    refute_empty filled(SEED, extra: "class Label; attr_reader :title; end")
    assert_empty filled(SEED, extra: "def expose = @items")
    assert_empty filled(SEED, extra: "class Basket; def alter = @items.clear; end")
    assert_empty filled(SEED, extra: "def alter(basket) = basket.instance_variable_get(:@items)")
  end
end
