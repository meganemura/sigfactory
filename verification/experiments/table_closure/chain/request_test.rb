# frozen_string_literal: true

require "minitest/autorun"
require_relative "request"

class RequestTest < Minitest::Test
  def test_keys_and_mutation_markers
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def label = params.require(:item).permit(:title)
        def price = params.require("item").permit(:price)
        def other(x) = params.require(x).permit(:key)
        def replace(value)
          params[:item] = value
          request.set_header("action_dispatch.request.parameters", value)
          request.path_parameters = value
        end
      end
    RUBY
    scan = Chain::Request.new(:origin).initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    scan.build
    assert_equal({reads: 2, distinct: 1, frequencies: {2 => 1},
                  markers: {params_call: 1, header_call: 1, header: 1, writer: 1}}, scan.inventory(tree))
  end
end
