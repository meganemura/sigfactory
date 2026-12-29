# frozen_string_literal: true

require "minitest/autorun"
require_relative "captured_formal"

class CapturedFormalTest < Minitest::Test
  def source(body)
    scan = Chain::CapturedFormal.new
    scan.scan(Prism.parse("class Shop; def sell(price: 2); #{body}; end; end").value)
    key, nodes = scan.defs.first
    read = ResponseRoute.nodes(nodes.first).grep(Prism::LocalVariableReadNode).first
    scan.formal(read, key)
  end

  def test_method_capture
    assert_equal "p:::Shop#sell(price)", source("items.each { consume(price) }")
    assert_equal "p:::Shop#sell(price)", source("items.each { more.each { consume(price) } }")
    assert_nil source("items.each { |price| consume(price) }")
    assert_nil source("items.each { |price| more.each { consume(price) } }")
    assert_nil source("items.each { price = nil; consume(price) }")
    assert_nil source("binding; items.each { consume(price) }")
  end
end
