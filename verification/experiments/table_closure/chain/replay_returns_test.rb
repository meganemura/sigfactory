# frozen_string_literal: true

require "minitest/autorun"
require_relative "replay_returns"

class ReplayReturnsTest < Minitest::Test
  M = "m:::Shop#price"
  P = "p:::Shop#price(item)"
  S = "v:::Shop@item"
  TYPE = {M=>[:typed,"::Integer"]}

  def replay(code,focus: TYPE,paid: false)
    scan = Chain::ReplayReturns.new
    scan.scan(Prism.parse("class Shop; def price(item); #{code}; end; end").value)
    graph = Chain::Graph.new
    graph.add(M,:call,stop: :unknown)
    graph.add(P,:pass,source: S)
    graph.add(S,:field,stop: :unknown)
    model = Chain::ProductBaseline.new([graph,[M,P,S],[],[],[]],
      {M=>[:untyped,nil],P=>[:untyped,nil],S=>paid ? [:untyped,nil] : [:typed,"::Item"]})
    scan.apply(model,TYPE,{P=>"(::Item)"},focus)
  end

  def test_every_send_is_charged
    app = replay("item.price.round")
    fees = app.prices.select { |_,kind| kind == :review }.keys
    assert_equal 2,fees.size
    refute app.replay(fees.take(1)).key?(M)
    proof = app.replay(fees).fetch(M)
    assert_equal Set[S],proof.products
    assert_equal Set["::Integer"],proof.types
  end

  def test_no_transfer
    [replay("item.price",focus: {}),replay("item.price",paid: true),
     replay("item = other; item.price"),replay("item.send(:price)")].each do |app|
      assert_empty app.requirements.fetch(M)
    end
  end
end
