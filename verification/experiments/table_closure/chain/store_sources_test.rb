# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "store_sources"

class StoreSourcesTest < Minitest::Test
  ID = "m:::Shop#run"
  def trial(expr,late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def run; #{expr}; end\nend")
      methods = {"run"=>["/runbox/app/app/shop.rb",2,"run"],"cost"=>0,"tax"=>0}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::StoreSources.new({"modules"=>mods,"constants"=>["Shop"]},late).index(root,Class.new { def resolve(...) = nil; def invariant(...) = nil }.new)
      scan.cohort = Set[ID]
      graph = Chain::Graph.new
      graph.add(ID,:outside,stop: :call_result)
      model = scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
      fees = model.prices.keys-[ID]
      fees.each { |f| assert_empty model.replay(fees-[f]) }
      model.replay(fees)[ID]
    end
  end

  def test_rhs
    assert_equal 1,trial("self.tax = cost(1)").decisions.size
    assert_includes trial("self[0] = 2").types,"::Integer"
    assert_includes trial("self&.tax = cost(1)").types,"nil"
    assert_nil trial("self.tax = missing(2)")
    assert_nil trial("self.tax = cost(1)",late:Set[["Shop","cost"]])
  end

  def test_short_circuit
    assert_equal 2,trial("self.tax ||= cost(1)").decisions.size
    assert_includes trial("self.tax &&= cost(1)").types,"false"
    assert_nil trial("self.missing ||= cost(1)")
    assert_nil trial("self.tax ||= raise")
    assert_nil trial("@tax ||= cost(1)")
  end
end
