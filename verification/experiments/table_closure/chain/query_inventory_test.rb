# frozen_string_literal: true

require "minitest/autorun"
require_relative "query_inventory"

class QueryInventoryTest < Minitest::Test
  class Fixture < Chain::QueryInventory
    def find_type(node, _modules)
      return unless node.is_a?(Prism::CallNode) && node.name == :find_by && node.receiver.is_a?(Prism::ConstantReadNode)
      [:find, "::#{node.receiver.slice} | nil"]
    end
  end

  def test_all_writes
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def order
          @buyer = Customer.find_by(id: 1)
          @price = Item.find_by(id: 2)
          @stock = Item.find_by(id: 3)
        end
        def change
          @buyer = unknown
          @price = Sale.find_by(id: 4)
          @stock = Item.find_by(id: 5)
        end
      end
    RUBY
    result = Fixture.new.survey(tree, {}, {})
    assert_equal({ find: 1 }, result[:candidates])
    assert_equal({ uncovered: 1, different_models: 1 }, result[:failures])
    assert_equal({ unchecked: 1 }, result[:checks])
  end
end
