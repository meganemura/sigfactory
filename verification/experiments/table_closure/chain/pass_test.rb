# frozen_string_literal: true

require "minitest/autorun"
require_relative "pass"

class PassTest < Minitest::Test
  def test_supply_only_one_of_two_calls
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def label = show(params[:title])
        def show(x) = x
        def cost = price(params[:amount])
        def sale = price(unknown)
        def price(x) = x
      end
    RUBY
    scan = Chain::Pass.new(:origin).initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    scan.build
    modules = { "Shop" => { "class" => true, "objects" => [Chain::Params::STRONG] },
                Chain::Params::STRONG => { "methods" => { "params" => 0 } } }
    result = scan.impact(tree, modules)
    assert_equal 2, result[:linked]
    assert_equal 1, result[:blocked]
    assert_equal 1, result[:reached]
    assert_equal({"m" => 2}, result[:following])
  end
end
