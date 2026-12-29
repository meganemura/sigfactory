# frozen_string_literal: true

require "minitest/autorun"
require_relative "opaque_constants"

class OpaqueConstantsTest < Minitest::Test
  def test_first_component_can_be_shadowed_by_an_autoload_or_value
    row = {"itself"=>["<Shop::Cart>"],"own"=>{"build"=>["/app/cart.rb",1,"build"]}}
    table = {"modules"=>{"Shop::Cart"=>row},"constants"=>%w[Shop Shop::Cart],"others"=>[],"later"=>[]}
    relative = Prism.parse("Shop::Cart.build").value.statements.body.first
    absolute = Prism.parse("::Shop::Cart.build").value.statements.body.first
    assert_equal :app, Chain::OpaqueConstants.new(table).screen(relative)
    %w[others later].each do |key|
      index = Chain::OpaqueConstants.new(table.merge(key=>["Branch::Shop"]))
      assert_equal :collision, index.screen(relative)
      assert_equal :app, index.screen(absolute)
    end
    table["constants"].delete("Shop")
    assert_equal :missing, Chain::OpaqueConstants.new(table).screen(absolute)
  end
end
