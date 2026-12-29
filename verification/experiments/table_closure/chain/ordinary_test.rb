# frozen_string_literal: true

require "minitest/autorun"
require_relative "ordinary"

class OrdinaryTest < Minitest::Test
  def test_common_receiver
    modules = {
      "Shop" => { "class" => true, "objects" => %w[Shop Prices], "methods" => { "stock" => [] } },
      "Market" => { "class" => true, "objects" => %w[Market Prices] },
      "Warehouse" => { "class" => true, "objects" => %w[Warehouse], "methods" => { "stock" => [] } },
      "Prices" => { "methods" => { "price" => [] } }
    }
    scan = Chain::Ordinary.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Order
        def buy(item)
          item.stock
          item.price
          item
        end
      end
    RUBY
    counts = scan.audit(modules, {})
    assert_equal 1, counts[:minimum_2]
    assert_equal 1, counts[:minimum_decisions]
    assert_equal 1, counts[:following]
    assert_equal 1, counts[:unverified]
  end

  def test_three_required
    assert_equal 3, Chain::Ordinary.minimum([7, 11, 13], 1)
  end
end
