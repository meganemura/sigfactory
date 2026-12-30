# frozen_string_literal: true

require "minitest/autorun"
require_relative "deferred_actuals"

class DeferredActualsTest < Minitest::Test
  def infer(body,late = Set.new)
    methods = %w[take run price].each_with_index.to_h { |m,i| [m,["/runbox/app/shop.rb",i+2,m]] }
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}}
    tree = Prism.parse("class Shop\n def take(x); x; end\n def run(y); #{body}; end\n def price; unknown; end\nend")
    assert tree.success?
    scan = Chain::DeferredActuals.new(table,late)
    graph = Chain::Graph.new
    id = "p:::Shop#take(x)"
    graph.add(id,:pass,stop: :parameter_shape)
    graph.add("p:::Shop#run(y)",:pass,stop: :outside)
    graph.add("m:::Shop#price",:return,stop: :outside)
    result = scan.apply([graph],tree.value,[[6,"/shop.rb",0]],nil).first
    assert_nil scan.facts[id]
    result.rows[id].first.source
  end

  def test_all_calls
    assert_equal "p:::Shop#run(y)",infer("v = y; take(v); take(y)")
    assert_equal "m:::Shop#price",infer("take(price); take(self.price)")
    assert_nil infer("take(y); take(price)")
    assert_nil infer("take(y); take(unknown)")
    assert_nil infer("take(y); take(1)")
    assert_nil infer("take(price)",Set[["Shop","price"]])
    assert_nil infer("take(y)",Set[["Shop","take"]])
  end
end
