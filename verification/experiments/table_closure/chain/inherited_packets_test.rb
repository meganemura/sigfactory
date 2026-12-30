# frozen_string_literal: true

require "minitest/autorun"
require_relative "inherited_packets"

class InheritedPacketsTest < Minitest::Test
  def trial(expr,late:Set.new,method:"buy")
    tree = Prism.parse("class Shop\n def buy(x); end\nend\nclass Branch < Shop\n def #{method}(y); #{expr}; end\nend")
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"buy"=>["/runbox/app/shop.rb",2,"buy"]}},
      "Branch"=>{"class"=>true,"objects"=>%w[Branch Shop],"methods"=>{method=>["/runbox/app/shop.rb",5,method]}}}
    scan = Chain::InheritedPackets.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[6,"/shop.rb",0]],nil)
    id,src = "p:::Shop#buy(x)","p:::Branch##{method}(y)"
    g = Chain::Graph.new
    [id,src].each { |i| g.add(i,:outside,stop: :outside) }
    m = scan.apply(Chain::ProductBaseline.new([g,[id,src],[],[],[]],{id=>[:untyped,nil],src=>[:typed,"::String"]}))
    assert_nil m.replay([])[id]
    m.replay(m.prices.key(:review) ? [m.prices.key(:review)] : [])[id]
  end

  def test_template
    assert_equal Set["::String"],trial("buy(y)",method:"run").types
    assert_nil trial("buy(y)",method:"run",late:Set[["Branch","buy"]])
  end

  def test_parent
    assert_equal Set["::String"],trial("super").types
    assert_equal Set["::Integer"],trial("super(1)").types
    assert_nil trial("y = 1; super")
    assert_nil trial("super",late:Set[["Branch","buy"]])
    assert_nil trial("super(unknown)")
    assert_nil trial("later { super }")
  end
end
