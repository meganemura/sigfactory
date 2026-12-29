# frozen_string_literal: true

require "minitest/autorun"
require_relative "complex_ancestry"

class ComplexAncestryTest < Minitest::Test
  def test_receiver_syntax_without_inferred_class
    {"self.wrap {}"=>:self,"wrap {}"=>:self,"shop.wrap {}"=>:call_result,
     "Shop.wrap {}"=>:constant,"@shop.wrap {}"=>:field,"x = nil; x.wrap {}"=>:local}.each do |code,kind|
      call = Prism.parse(code).value.statements.body.last
      assert_equal kind,Chain::ComplexAncestry.receiver(call)
    end
  end
end
