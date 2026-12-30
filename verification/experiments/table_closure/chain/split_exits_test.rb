# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "split_exits"

class SplitExitsTest < Minitest::Test
  ID = "m:::Shop#run"
  def trial(expr,late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def run; #{expr}; end\nend")
      methods = {"run"=>["/runbox/app/app/shop.rb",2,"run"],"cost"=>0,"tax"=>0}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::SplitExits.new({"modules"=>mods,"constants"=>["Shop"]},late).index(root,nil)
      scan.cohort = Set[ID]
      graph = Chain::Graph.new
      graph.add(ID,:outside,stop: :call_result)
      model = scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
      fees = model.prices.keys-[ID]
      fees.each { |f| assert_empty model.replay(fees-[f]) }
      model.replay(fees)[ID]
    end
  end

  def test_branches
    proof = trial("return 1 if flag; cost(2)")
    assert_equal 1,proof.decisions.size
    assert_includes proof.types,"::Integer"
    assert_includes trial("if flag; cost(2); end").types,"nil"
    assert_equal 2,trial("case flag; when 1; cost(2); when 2; tax(3); else; false; end").decisions.size
  end

  def test_receiver_union
    assert_equal 1,trial("flag ? (other ? self : self).cost(1) : 2").decisions.size
    assert_nil trial("flag ? (other ? self : nil).cost(1) : 2")
  end

  def test_not_a_source
    assert_nil trial("flag ? cost(1) : tax(1)")
    assert_nil trial("flag ? cost(1) : nil",late:Set[["Shop","cost"]])
    assert_nil trial("begin; flag ? cost(1) : 3; ensure; return 4; end")
    assert_nil trial("flag ? missing(1) : 2")
  end
end
