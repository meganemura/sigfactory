# frozen_string_literal: true

require "minitest/autorun"
require_relative "writer_routes"

class WriterRoutesTest < Minitest::Test
  def test_missing_macro_and_shared_input
    tree = Prism.parse(<<~RUBY).value
      class Shop
        attr_writer :name, :sale
      end
      class Store
        attribute :name, :string
        attr_writer :price, :sale
      end
      class Order
        def save
          @shop.name = "a"
          @shop.price = 1
          update(@shop)
        end
        def update(item)
          item.sale = true
        end
      end
    RUBY
    scan = Chain::WriterRoutes.new
    scan.scan(tree)
    original, expanded, joined = scan.audit({})[:partitions]
    assert_equal 2, original[:conflict_sites]
    assert_equal 2, expanded[:unique_sites]
    assert_equal 1, expanded[:ambiguous_sites]
    assert_equal 3, joined[:unique_sites]
    assert_equal 1, joined[:requirements]
  end

  def test_reassignment
    scan = Chain::WriterRoutes.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        attr_writer :sale
        def save
          a = Shop.new
          a.sale = true
          b = Shop.new
          b = other
          b.sale = false
        end
      end
    RUBY
    assert_equal({ constructor: 1, local: 1 }, scan.audit({})[:routes])
  end
end
