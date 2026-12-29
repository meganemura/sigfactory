# frozen_string_literal: true

require "minitest/autorun"
require_relative "opaque_inputs"

class OpaqueInputsTest < Minitest::Test
  def root(body)
    scan = Chain::Source.new
    scan.scan(Prism.parse("class Shop; def quote(cart); #{body}; end; end").value)
    key = scan.defs.keys.first
    call = scan.defs[key].first.body.body.last
    scan.define_singleton_method(:lexical) { |_| key }
    Chain::OpaqueInputs.root(call,scan)
  end

  def test_chain_inputs
    assert_equal [:parameter,"p:::Shop#quote(cart)"], root("cart.items.price")
    assert_equal [:field,"v:::Shop@cart"], root("@cart.items.price")
    assert_equal [:written,nil], root("cart = other; cart.price")
    assert_equal [:shadow,nil], root("list.each { |cart| cart.price }; cart.price")
  end
end
