# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "local_sources"

class LocalSourcesTest < Minitest::Test
  ID = "m:::Shop#run"
  def trial(expr,late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def run; #{expr}; end\nend")
      methods = {"run"=>["/runbox/app/app/shop.rb",2,"run"],"cost"=>0,"tax"=>0}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::LocalSources.new({"modules"=>mods,"constants"=>["Shop"]},late).index(root,Class.new { def resolve(...) = nil; def invariant(...) = nil }.new)
      scan.cohort = Set[ID]
      graph = Chain::Graph.new
      graph.add(ID,:outside,stop: :call_result)
      model = scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
      fees = model.prices.keys-[ID]
      fees.each { |f| assert_empty model.replay(fees-[f]) }
      model.replay(fees)[ID]
    end
  end

  def test_reaching_providers
    assert_equal 1,trial("x = cost(1); y = x; y").decisions.size
    assert_equal 1,trial("x = cost(1); x = cost(2) if flag; x").decisions.size
    assert_equal 2,trial("x = cost(1); x = tax(2) if flag; x").decisions.size
    assert_includes trial("x = cost(1) if flag; x").types,"nil"
    assert_equal 1,trial("x = unknown; x = cost(2); x").decisions.size
  end

  def test_incomplete
    assert_nil trial("x = cost(1); x = missing if flag; x")
    assert_nil trial("x = cost(1); change { x = missing }; x")
    assert_nil trial("x = cost(1); x",late:Set[["Shop","cost"]])
    assert_nil trial("x = cost(1); binding; x")
  end
end
