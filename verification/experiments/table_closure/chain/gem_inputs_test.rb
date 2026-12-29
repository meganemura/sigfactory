# frozen_string_literal: true

require "minitest/autorun"
require_relative "gem_inputs"

class GemInputsTest < Minitest::Test
  def pack(formals, actuals)
    parsed = Prism.parse("def buy(#{formals}); end; buy(#{actuals})")
    assert parsed.success?
    body, call = parsed.value.statements.body
    arg = ResponseRoute.nodes(call).grep(Prism::InstanceVariableReadNode).first
    Chain::GemInputs.pack(body.parameters, call, arg)
  end

  def test_packing
    assert_equal :hash_value, pack("items = nil", "item: @item")
    assert_equal :rest, pack("*items", "@item")
    assert_equal :rest_hash, pack("*items", "item: @item")
    assert_equal :forward, pack("...", "item: @item")
    assert_equal :opaque, pack("*items", "item: @item, **options")
    assert_equal :opaque, pack("items = nil", "x, item: @item")
  end
end
