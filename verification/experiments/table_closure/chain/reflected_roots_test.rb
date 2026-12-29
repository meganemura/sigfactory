# frozen_string_literal: true

require "minitest/autorun"
require_relative "reflected_roots"

class ReflectedRootsTest < Minitest::Test
  def setup
    model = {"name"=>"Shop","scopes"=>["open"],"attributes"=>[{"name"=>"price"}],
      "associations"=>[{"name"=>"item","model"=>"Item"},{"name"=>"source","model"=>"Item","polymorphic"=>true}]}
    @scan = Chain::ReflectedRoots.new([model],Set[["Shop::<<self","open"]])
  end

  def token(owner,name,eigen = false)
    "external:" + JSON.generate([["::#{owner}",eigen,name],nil])
  end

  def test_independent_candidates
    assert_equal [:scope,true],@scan.classify(token("Shop","open",true))
    assert_equal [nil,false],@scan.classify(token("Shop","open"))
    assert_equal [:column,false],@scan.classify(token("Shop::GeneratedAttributeMethods","price="))
    assert_equal [nil,false],@scan.classify(token("Shop","price"))
    assert_equal [nil,false],@scan.classify(token("Shop::GeneratedAssociationMethods","source"))
  end

  def test_direct_receiver_only
    root = token("Shop::GeneratedAssociationMethods","item")
    demands = {"slot"=>[[root]]}
    fee = 'review:["slot",0,0]'
    assert_equal :association,@scan.receiver(fee,demands,{})
    assert_nil @scan.receiver('review:["slot",0,1]',demands,{})
    assert_equal :known_model,@scan.receiver(fee,demands,{root=>Set["::Shop"]})
    refute_equal :known_model,@scan.receiver(fee,demands,{root=>Set["::Shop","nil"]})
  end
end
