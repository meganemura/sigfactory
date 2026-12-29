# frozen_string_literal: true

require "minitest/autorun"
require_relative "field_routes"

class FieldRoutesTest < Minitest::Test
  def scan
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def buy(item:, count: 1)
          item
        end
        def order
          @item = stock
          buy(item: @item)
          buy(other: @item)
          @client.buy(item: @item)
        end
      end
    RUBY
    result = Chain::FieldRoutes.new.initialize_mode([:branch, :short_circuit])
    result.scan(tree)
    result
  end

  def test_matching_does_not_imply_all_calls_are_bound
    counts = scan.report.fetch(:keyword)
    assert_equal 3, counts[:total]
    assert_equal 1, counts[:added]
    assert_equal 1, counts[:reasons][:unknown_keyword]
    assert_equal 1, counts[:reasons][:receiver]
    assert_equal 1, scan.compare[:barrier]
  end
end
