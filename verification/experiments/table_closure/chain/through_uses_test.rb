# frozen_string_literal: true

require "minitest/autorun"
require_relative "through_uses"

class ThroughUsesTest < Minitest::Test
  def test_owner_and_yield_shape
    scan = Chain::ThroughUses.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def prices
          items.map(&:price)
          items.each { |item| item.price }
          items.each { |x, y| x }
          items.map { |i| i.items }
        end
      end
      class Branch
        def list
          items
          @shop.items
        end
      end
    RUBY
    result = scan.uses({ ["Shop", "items"] => "Item" }, "v:::Branch@shop" => [:typed, "::Shop"])
    assert_equal({ lexical: 4, different: 1, signature: 1 }, result[:origins])
    assert_equal 2, result[:roles][[:lexical, :parameter]]
    assert_equal 1, result[:roles][[:lexical, :symbol]]
    assert_equal 1, result[:roles][[:signature, :tail]]
    assert_nil Chain::ThroughUses.owner([:typed, "::Shop | nil"])
  end
end
