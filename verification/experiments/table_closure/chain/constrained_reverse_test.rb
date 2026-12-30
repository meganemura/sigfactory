# frozen_string_literal: true

require "minitest/autorun"
require_relative "constrained_reverse"

class ConstrainedReverseTest < Minitest::Test
  def trial(code,late:Set.new,custom:false,child:false)
    tree = Prism.parse("class Shop\n def cost; 1; end\n def run(x); #{code}; end\nend")
    assert tree.success?
    call = ResponseRoute.nodes(tree.value).grep(Prism::CallNode).find { |n| n.name==:cost }
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>","Class","Module"],
      "own"=>custom ? {"==="=>0} : {},"methods"=>{"cost"=>["/runbox/app/shop.rb",2,"cost"]}},
      "Class"=>{"methods"=>{"new"=>0}},"Module"=>{"methods"=>{"==="=>0}}}
    mods["Sale"] = {"class"=>true,"objects"=>%w[Sale Shop],"methods"=>{"cost"=>0}} if child
    scan = Chain::ConstrainedReverse.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[5,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    id,src = "m:::Shop#run","m:::Shop#cost"
    graph.add(id,:return,stop: :receiver)
    graph.add(id,:return,literal:"nil") if code.start_with?("return","case")
    graph.add(src,:return,stop: :outside)
    inv = {id=>[:untyped,nil],src=>[:typed,"::Integer"]}
    model = Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv)
    site = [["::Shop",false,"run"],call.type,call.location.start_offset,call.location.end_offset]
    result = scan.apply_external(model,nil,{},id=>[[graph.rows[id].first,site]])
    assert_nil result.replay([])[id]
    result.replay(result.prices.select { |_,v| v==:review }.keys)[id]&.types
  end

  def test_constraints
    code = "return unless Shop === x; x.cost"
    assert_equal Set["nil","::Integer"],trial(code)
    assert_equal Set["::Integer"],trial("x=Shop.new; x.cost")
    assert_equal Set["nil","::Integer"],trial("case x; when Shop then x.cost; end")
    assert_nil trial(code,custom:true)
    assert_nil trial(code,child:true)
    assert_nil trial(code,late:Set[["Module","==="]])
    assert_nil trial("return unless Shop === x; x = other; x.cost")
    assert_nil trial("x.cost")
    assert_nil trial("x = flag ? Shop.new : other; x.cost")
  end
end
