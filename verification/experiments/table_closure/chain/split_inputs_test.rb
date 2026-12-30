# frozen_string_literal: true

require "minitest/autorun"
require_relative "split_inputs"

class SplitInputsTest < Minitest::Test
  ID = "p:::Shop#buy(x)"

  def trial(calls)
    parsed = Prism.parse("class Shop\n def buy(x); end\n def run(a); #{calls}; end\nend")
    assert parsed.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"buy"=>["/runbox/app/shop.rb",2,"buy"]}}}
    scan = Chain::SplitInputs.new({"modules"=>mods,"constants"=>mods.keys},Set.new)
    scan.setup(parsed.value,[[4,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    graph.add(ID,:outside,stop: :outside)
    scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
  end

  def test_partial
    m = trial("buy(1); buy(a); buy(*a)")
    fees = m.prices.keys-[ID]
    assert_equal 3,fees.count { |f| m.prices[f]==:review }
    assert_equal 2,fees.count { |f| m.prices[f]==:external }
    proof = m.replay(fees).fetch(ID)
    assert_includes proof.types,"::Integer"
    assert_equal 3,proof.types.size
    fees.each { |f| assert_empty m.replay(fees-[f]) }
    assert_empty m.replay(fees+[ID])
  end

  def test_no_independent_actual
    ["buy(a)","buy(*a); buy(a)","a.buy(1)"].each do |calls|
      m = trial(calls)
      assert_empty m.replay(m.prices.keys-[ID])
    end
  end
end
