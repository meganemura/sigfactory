# frozen_string_literal: true

require "minitest/autorun"
require_relative "complete_exits"

class CompleteExitsTest < Minitest::Test
  def edges(body,late = Set.new,formal: false)
    tree = Prism.parse("class Shop\n def price; external; end\n def cost; external; end\n def run#{"(arg)" if formal}; #{body}; end\nend")
    assert tree.success?
    methods = %w[price cost].each_with_index.to_h { |name,i| [name,["/runbox/app/shop.rb",i+2,name]] }
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
    scan = Chain::CompleteExits.new({"constants"=>["Shop"],"modules"=>mods},late)
    graph = Chain::Graph.new
    id = "m:::Shop#run"
    graph.add(id,:return,stop: :receiver)
    graph.add("p:::Shop#run(arg)",:pass,stop: :no_visible_call) if formal
    graph.add(id,:gate,source: "review:" + JSON.generate([id,0,0]))
    methods.each_key { |name| graph.add("m:::Shop##{name}",:return,stop: :outside) }
    scan.apply([graph],tree.value,[[6,"/shop.rb",0]],nil).first.rows[id]
  end

  def test_all_branches
    assert_equal %w[m:::Shop#price m:::Shop#cost],edges("return price if flag; self.cost").map(&:source)
    assert_equal ["m:::Shop#price","nil"],edges("if flag; price; end").map { |e| e.source || e.literal }
    assert_equal ["m:::Shop#cost","::Integer"],edges("case x; when 1; cost; else 2; end").map { |e| e.source || e.literal }
  end

  def test_unresolved
    assert_equal :receiver,edges("return unknown if flag; price").first.stop
    assert_equal :receiver,edges("flag ? price : cost",Set[["Shop","cost"]]).first.stop
    assert_equal :receiver,edges("return price, cost if flag; price").first.stop
  end

  def test_transfer_inputs
    paths = edges("v = flag ? price : arg; v",formal: true)
    assert_equal ["m:::Shop#price","p:::Shop#run(arg)"],paths.map(&:source)
    assert_equal :receiver,edges("v = price if flag; v",formal: true).first.stop
    assert_equal :receiver,edges("arg = external; flag ? price : arg",formal: true).first.stop
    assert_equal :receiver,edges("v = price; v = cost; v").first.stop
  end
end
