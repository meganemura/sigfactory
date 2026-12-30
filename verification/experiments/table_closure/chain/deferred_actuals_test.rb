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
    return yield(result,id) if block_given?
    result.rows[id].first.source
  end

  def test_all_calls
    assert_equal "p:::Shop#run(y)",infer("v = y; take(v); take(y)")
    assert_equal "m:::Shop#price",infer("take(price); take(self.price)")
    assert_nil infer("take(y); take(unknown)")
    assert_nil infer("take(price)",Set[["Shop","price"]])
    assert_nil infer("take(y)",Set[["Shop","take"]])
  end

  def test_multiple_inputs
    y = "p:::Shop#run(y)"
    price = "m:::Shop#price"
    infer("take(y); take(price); take(y)") do |graph,id|
      assert_equal Set[y,price],graph.rows[id].map(&:source).to_set
      assert_nil graph.close({y=>"::Integer"})[id]
      assert_nil graph.close({y=>"::Integer",price=>"::String"})[id]
      assert_equal "::Integer",graph.close({y=>"::Integer",price=>"::Integer"})[id].type
    end
    infer("take(y); take(1)") do |graph,id|
      assert_nil graph.close({y=>"::String"})[id]
      assert_equal "::Integer",graph.close({y=>"::Integer"})[id].type
    end
    assert_nil infer("take(y); take(price); take(unknown)")
  end

  def test_branch_actuals
    y = "p:::Shop#run(y)"
    price = "m:::Shop#price"
    infer("take(flag ? self.price : y)") do |graph,id|
      assert_equal Set[y,price],graph.rows[id].map(&:source).to_set
      assert_nil graph.close({y=>"::String"})[id]
      assert_equal "::String",graph.close({y=>"::String",price=>"::String"})[id].type
    end
    infer("v = case flag; when 1 then y; end; take(v)") do |graph,id|
      assert_equal Set[y,"nil"],graph.rows[id].map { |e| e.source || e.literal }.to_set
    end
    assert_nil infer("take(flag ? y : unknown)")
    assert_nil infer("take(flag ? y : price)",Set[["Shop","price"]])
    assert_nil infer("take(flag ? y : [external])")
  end
end
