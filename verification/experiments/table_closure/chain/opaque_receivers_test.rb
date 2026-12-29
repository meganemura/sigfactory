# frozen_string_literal: true

require "minitest/autorun"
require_relative "opaque_receivers"

class OpaqueReceiversTest < Minitest::Test
  def test_lexical_and_explicit
    {"price"=>[:self,["::Shop",false]],"Shop.price"=>[:constant,["Shop",true]],
     "cart.price"=>[:send,nil],"1.to_s"=>[:literal,["::Integer",false]]}.each do |text,expected|
      call = Prism.parse(text).value.statements.body.first
      assert_equal expected,Chain::OpaqueReceivers.receiver(call,["::Shop",false,"total"])
    end
  end
end
