# frozen_string_literal: true

require "minitest/autorun"
require_relative "returned_calls"

class ReturnedCallsTest < Minitest::Test
  def trial(caller_body,extra:"",cycle:false,late:false)
    source = <<~RUBY
      class Shop
        def helper
          unknown
        end
        def run
          #{caller_body}
        end
        #{extra}
      end
    RUBY
    tree = Prism.parse(source)
    assert tree.success?
    methods = {
      "helper"=>["/runbox/app/shop.rb",2,"helper"],
      "run"=>["/runbox/app/shop.rb",5,"run"]
    }
    modules = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
    scan = Chain::ReturnedCalls.new({"constants"=>modules.keys,"modules"=>modules},
      late ? Set[["Shop","helper"]] : Set.new)
    scan.prepare(tree.value,[[source.lines.size+1,"/shop.rb",0]])
    id,src = "m:::Shop#helper","m:::Shop#run"
    g = Chain::Graph.new
    g.add(id,:outside,stop: :no_visible_call)
    g.add(src,:return,source:id)
    inv = {id=>[:untyped,nil],src=>cycle ? [:untyped,nil] : [:typed,"::String"]}
    model = scan.apply(Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv))
    fees = model.prices.select { |_,v| v==:review }.keys
    assert_nil model.replay([])[id]
    assert_nil model.replay(fees)[id] if cycle
    model.replay(cycle ? fees+[src] : fees)[id]
  end

  def test_returned_call_constraints
    proof = trial("y = helper; y")
    assert_equal Set["::String"],proof.types
    assert_equal Set["m:::Shop#run"],proof.products
    assert_equal Set[[:decision,"m:::Shop#run"]],trial("helper",cycle:true).types
    assert trial("return helper")
    assert trial("flag ? helper : nil")
    assert_nil trial("y = helper; return y if flag; y")
    assert_nil trial("helper; nil")
    assert_nil trial("x = helper; x = 1; x")
    assert_nil trial("begin; helper; ensure; return nil; end")
    assert_nil trial("helper",extra:"before_action :helper")
    assert_nil trial("helper",late:true)
    assert_nil trial("helper { 1 }")
    assert_nil trial("self&.helper")
  end
end
