# frozen_string_literal: true

require "minitest/autorun"
require_relative "reads"

class ReadsTest < Minitest::Test
  def test_lexical_population_and_consumers
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def title = params[:label].to_s
        def amount = price(params[:price])
        def price(x) = x
        def each_item = items.map { params[:item] }
        def fetch_label = params.fetch(:label, nil)
      end
    RUBY
    scan = Chain::Reads.new(:origin).initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    scan.build
    modules = { "Shop" => { "class" => true, "objects" => [Chain::Params::STRONG] },
                Chain::Params::STRONG => { "methods" => { "params" => 0 } } }
    result = scan.inventory(tree, modules)
    assert_equal 4, result[:population]
    assert_equal 3, result[:lexical]
    assert_equal({index: 2, fetch: 1}, result[:operations])
    assert_equal({conversion: 1}, result[:sends])
    assert_equal({positional: 1}, result[:arguments])
    assert_equal({send: 1, argument: 1}, result[:consumers])
  end
end
