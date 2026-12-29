# frozen_string_literal: true

require "minitest/autorun"
require_relative "first_producer"

class FirstProducerTest < Minitest::Test
  def classify(body, original = "cart", signed = false)
    scan = Chain::FirstProducer.new
    scan.scan(Prism.parse("class Shop; def cart; #{body}; end; end").value)
    call = Prism.parse("cart.item.price").value.statements.body.first
    modules = { "Shop" => { "objects" => ["Shop"], "methods" => { "cart" => ["shop.rb",1,original] } } }
    index = Object.new
    index.define_singleton_method(:signed?) { |_| signed }
    scan.evidence(call,["::Shop",false,"sell"],modules,index)
  end

  def test_only_first_hop
    assert_equal :literal, classify("1")
    assert_equal :source, classify("return nil if closed?; 1")
    assert_equal :unknown, classify("1","other",true)
    assert_equal :signature, classify("1","cart",true)
  end
end
