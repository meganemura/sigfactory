# frozen_string_literal: true

require "minitest/autorun"
require_relative "conversion_exits"

class ConversionExitsTest < Minitest::Test
  def test_alternatives_preserved
    {"x.to_i"=>:scalar,"x&.to_i"=>:complex,"return nil if x; x.to_s"=>:partial,
     "x.to_h"=>:container}.each do |expr,kind|
      node = Prism.parse("def price(x); #{expr}; end").value.statements.body.first
      assert_equal kind,Chain::ConversionExits.screen(node)
    end
  end
end
