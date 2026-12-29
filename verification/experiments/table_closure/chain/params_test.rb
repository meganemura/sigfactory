# frozen_string_literal: true

require "minitest/autorun"
require_relative "params"

class ParamsTest < Minitest::Test
  def test_write_markers
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def params = @_params
        def replace(value)
          self.params = value
          @_params ||= value
          send(:params=, value)
          instance_variable_set("@_params", value)
        end
      end
    RUBY
    assert_equal({override: 1, setter: 1, store: 1, indirect_marker: 2}, Chain::Params.writes(tree))
  end

  def test_unknown_ancestors_and_complex_keys
    scan = Chain::Params.new(:origin).initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def title = params.require(:item).permit(:title)
        def price = params.require([:item]).permit(:price)
      end
    RUBY
    scan.build
    info = { "class" => true, "objects" => ["Shop", Chain::Params::STRONG], "methods" => {} }
    modules = { "Shop" => info, Chain::Params::STRONG => { "methods" => { "params" => 0, "params=" => 0 } } }
    assert_equal({literal: 1, complex: 1}, scan.paths(modules)[:sites])
    info["objects"].unshift("Missing")
    assert_equal({reader: 2}, scan.paths(modules)[:sites])
  end
end
