# frozen_string_literal: true

require "minitest/autorun"
require_relative "nominal_closure"

class NominalClosureTest < Minitest::Test
  def run_shop(expr)
    source = "class Shop\n def start; middle; end\n def middle; #{expr}; end\n def price; 1; end\nend"
    tree = Prism.parse(source).value
    methods = %w[start middle price].each_with_index.to_h { |m,i| [m,["/runbox/app/shop.rb",i+2,m]] }
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}}
    scan = Chain::NominalClosure.new(table,Set.new)
    graph = Chain::Graph.new
    %w[start middle].each { |name| graph.add("m:::Shop##{name}",:return,stop: :control_flow) }
    graph.add("m:::Shop#price",:return,literal: "::Integer")
    scan.apply([graph],tree,[[6,"/shop.rb",0]],nil)
    scan.facts["m:::Shop#start"]
  end

  def test_implicit_class_constructor
    tree = Prism.parse("class Shop; def self.build; new(1); end; end").value
    shop = {"class"=>true,"itself"=>["<Shop>","Class"],"own"=>{}}
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>shop,"Class"=>{"methods"=>{"new"=>0}}}}
    id = "m:::Shop.build"
    build = lambda do |late|
      graph = Chain::Graph.new
      graph.add(id,:return,stop: :control_flow)
      scan = Chain::NominalClosure.new(table,late)
      scan.apply([graph],tree,[[2,"/shop.rb",0]],nil)
      scan.derived[id]
    end
    assert_equal "::Shop",build.call(Set.new)
    assert_nil build.call(Set[["Shop","new"]])
    shop["own"]["new"] = ["custom",1,"new"]
    assert_nil build.call(Set.new)
  end

  def test_propagation
    assert_equal Set["::Integer","nil"],run_shop("if open; price; end")
    assert_nil run_shop("if open; price; else external; end")
    assert_nil run_shop("start")
  end

  def test_union_receiver
    assert_equal Set["::Integer"],run_shop("x = if open; self; else self; end; x.price")
    assert_nil run_shop("x = if open; self; end; x.price")
  end
end
