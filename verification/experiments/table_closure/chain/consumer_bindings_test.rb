# frozen_string_literal: true

require "minitest/autorun"
require_relative "consumer_bindings"

class ConsumerBindingsTest < Minitest::Test
  def test_keywords_but_not_nested_hash_or_return
    scan = Chain::ConsumerBindings.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def price; 1; end
        def sell(cost:); end
        def demo
          sell(cost: price)
          sell(cost: {total: price})
          return price
        end
      end
    RUBY
    assert_equal({bound: 1,not_send: 2},scan.bindings.fetch("m:::Shop#price").tally)
  end
end
