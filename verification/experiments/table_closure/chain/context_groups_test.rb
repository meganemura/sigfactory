# frozen_string_literal: true

require "minitest/autorun"
require_relative "context_groups"

class ContextGroupsTest < Minitest::Test
  def test_crossing_partitions
    modules = {
      "Shop" => { "class" => true, "objects" => ["Shop"], "methods" => { "price" => [], "stock" => [] } },
      "Order" => { "class" => true, "objects" => ["Order"], "methods" => {} }
    }
    scan = Chain::ContextGroups.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Order
        def buy
          @first.price
          @first.stock
          @second.price
        end
        def sell
          @second.price
        end
      end
    RUBY
    result = scan.measure(modules, {})
    assert_equal 1, result[[true, false]]
    assert_equal 1, result[[false, true]]
    assert_equal 1, result[:direct_pair]
  end
end
