# frozen_string_literal: true

require "minitest/autorun"
require_relative "gem_owner"

class GemOwnerTest < Minitest::Test
  def test_receiver
    {"Shop.new.price(1)"=>:owner,"Shop.price(1)"=>:constant,
     "price(1)"=>:shared_file,"other.price(1)"=>:unknown}.each do |text,kind|
      node = Prism.parse(text).value.statements.body.first
      assert_equal kind,Chain::GemOwner.classify_call(node,["::Shop",false,"price"],true)
    end
  end
end
