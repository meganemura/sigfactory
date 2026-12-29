# frozen_string_literal: true

require "minitest/autorun"
require_relative "protocol_shapes"

class ProtocolShapesTest < Minitest::Test
  def shape(form,actual)
    node = Prism.parse("def charge#{form}; end").value.statements.body.first
    call = Prism.parse("item.charge#{actual}").value.statements.body.first
    Chain::ProtocolShapes.shape(node,call)
  end

  def test_retain_unresolved_shapes
    assert_equal :reject,shape("(price)","()")
    assert_equal :accept,shape("(price,*items)","(1,2)")
    assert_equal :unknown,shape("(price)","(*items)")
    assert_equal :unknown,shape("","(**opts)")
    assert_equal :reject,shape("(price:)","(other: 1)")
    assert_equal :unknown,Chain::ProtocolShapes.shape(nil,nil)
  end
end
