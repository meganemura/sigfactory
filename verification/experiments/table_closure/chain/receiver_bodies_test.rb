# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_bodies"

class ReceiverBodiesTest < Minitest::Test
  def test_constructor_shape
    {"@x ||= Shop.new"=>:memo_new,"@x ||= factory.new"=>:memo_other,
     "return if skip; @x ||= Shop.new"=>:control,"Shop.new"=>:new}.each do |text,kind|
      body = Prism.parse("def item; #{text}; end").value.statements.body.first.body
      assert_equal kind, Chain::ReceiverBodies.kind(body)
    end
  end
end
