# frozen_string_literal: true

require "minitest/autorun"
require_relative "argument_ceiling"

class ArgumentCeilingTest < Minitest::Test
  def test_hidden_and_cross_name
    assert_equal 2, Chain::ArgumentCeiling.residual({"price"=>[nil,0,0],"total"=>[0]})
    assert_equal 0, Chain::ArgumentCeiling.residual({"price"=>[nil,["shop.rb",1,"price"]]})
  end
end
