# frozen_string_literal: true

require "minitest/autorun"
require_relative "actual_producers"

class ActualProducersTest < Minitest::Test
  def source(code,original = "price")
    scan = Chain::ActualProducers.new
    scan.scan(Prism.parse("class Shop; def price; end; end").value)
    graph = Chain::Graph.new
    key = scan.defs.keys.first
    graph.add(scan.method_id(key),:return,stop: :outside)
    modules = { "Shop" => { "objects" => ["Shop"], "methods" => { "price" => ["shop.rb",1,original] } } }
    scan.producer(Prism.parse(code).value.statements.body.first,key,modules,graph)
  end

  def test_require_indexed_self_call
    assert_equal "m:::Shop#price", source("price")
    assert_nil source("price","other")
    assert_nil source("cart.price")
    assert_nil source("self&.price")
    assert_nil source("price { nil }")
  end
end
