# frozen_string_literal: true

require "minitest/autorun"
require_relative "yield_positions"

class YieldPositionsTest < Minitest::Test
  def test_result_positions
    {"yield; self"=>:unresolved,"if ready; yield; end"=>:result,
     "return yield if ready; self"=>:result,"other { yield }"=>:wrapped,
     "begin; yield; rescue; false; end"=>:result}.each do |text,kind|
      body = Prism.parse("def wrap; #{text}; end").value.statements.body.first.body
      assert_equal kind,Chain::YieldPositions.shape(body)
    end
  end
end
