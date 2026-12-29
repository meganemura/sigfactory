# frozen_string_literal: true

require "minitest/autorun"
require_relative "send_identity"

class SendIdentityTest < Minitest::Test
  def test_receiver_shapes
    {"item"=>:implicit,"Shop.find(1)"=>:constant,"shop.item"=>:other,
     "shop.item = 1"=>:writer,"item&.next"=>:safe,"item.tap { work }"=>:block}.each do |text,kind|
      assert_equal kind, Chain::SendIdentity.shape(Prism.parse(text).value.statements.body.first)
    end
  end
end
