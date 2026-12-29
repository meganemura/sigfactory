# frozen_string_literal: true

require "minitest/autorun"
require_relative "arrays"
require_relative "map_join"

class ArraysTest < Minitest::Test
  def test_unknown_elements_and_escaping_block
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def title(items) = items.map { |x| x.label }.join(",")
        def empty(items) = items.map(&:label).join
        def early(items) = items.map { break 1 }.join
        def maybe(items) = items.map { |x| x.label }&.join
      end
    RUBY
    scan = Chain::MapJoin.new.initialize_mode([:shape])
    scan.scan(tree)
    scan.build
    table = scan.close({})
    assert_equal "::String", table.fetch("m:::Shop#title").type
    assert_includes table.fetch("m:::Shop#empty").requires, :map_array
    assert_includes table.fetch("m:::Shop#title").requires, :join_string
    refute table.key?("m:::Shop#early")
    refute table.key?("m:::Shop#maybe")
  end

  def test_element_and_missing_are_both_possible
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def title(items) = items.map(&:to_s).first
        def price(items) = items[3]
        def listing(items) = items.reverse.join(",")
        def several(items) = items.first(2)
        def safe(items) = items&.first
      end
    RUBY
    scan = Chain::Arrays.new
    scan.scan(tree)
    scan.build
    seeds = %w[title price listing several safe].to_h { |m| ["p:::Shop##{m}(items)", "::Array[::Integer]"] }
    table = scan.close(seeds)
    assert_equal "::Integer | nil", table.fetch("m:::Shop#price").type
    assert_equal "::String | nil", table.fetch("m:::Shop#title").type
    assert_equal "::String", table.fetch("m:::Shop#listing").type
    assert_includes table.fetch("m:::Shop#title").requires, :string_conversion
    refute table.key?("m:::Shop#several")
    refute table.key?("m:::Shop#safe")
    assert_raises(RuntimeError) { scan.close({seeds.keys.first => "::Array[untyped]"}) }
    assert_empty scan.close({})
  end
end
