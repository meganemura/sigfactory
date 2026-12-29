# frozen_string_literal: true

require "minitest/autorun"
require_relative "residual_tails"

class ResidualTailsTest < Minitest::Test
  def test_cycle
    index = {"x"=>[["/runbox/app/shop.rb",2,"x"]]}
    cache = {"x"=>[:forward,"x"]}
    assert_equal [:cycle,1],Chain::ResidualTails.follow("x",index,nil,nil,cache)
  end

  def test_constructor
    body = Prism.parse("def buy; Shop.new; end").value.statements.body.first.body
    assert_equal :constructor, Chain::ResidualTails.shape(body)
  end
end
