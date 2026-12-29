# frozen_string_literal: true

require "minitest/autorun"
require_relative "writer_lookup"

class WriterLookupTest < Minitest::Test
  def test_inherited_candidate
    scan = Chain::WriterLookup.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        attr_writer :price
      end
      class Store
        def buy
          @shop.price = 1
          @other.price = 2
        end
      end
    RUBY
    result = scan.inspect_routes({}, {
      "Shop" => { "class" => true, "objects" => ["Shop"], "methods" => { "price=" => [] } },
      "Market" => { "class" => true, "objects" => ["Market", "Shop"] }
    })
    assert_equal 2, result[:many_sites]
    assert_equal 2, result[:additional]
    assert_equal 1, result[:shared]
    assert_equal 2, result[:fragile]
  end

  def test_joint_lookup
    index = { a: Set[1, 2], b: Set[2, 3] }
    assert_equal [Set[2], 2], Chain::WriterLookup.intersection(index, [:a, :b])
  end
end
