# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "reader_paths"

class ReaderPathsTest < Minitest::Test
  def trial(leaf,late:Set.new,paid:false,child:false)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      Dir.mkdir("#{root}/.sigfactory")
      File.write("#{root}/.sigfactory/facts.json",JSON.generate(models:[]))
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; wrapper; end
          def wrapper; return self.cost; end
          def cost; #{leaf}; end
        end
      SRC
      methods = %w[run wrapper cost].map.with_index { |n,i| [n,["/runbox/app/app/shop.rb",i+2,n]] }.to_h
      methods["external"] = 0
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      mods["Sale"] = {"class"=>true,"objects"=>%w[Sale Shop],"methods"=>{}} if child
      table = {"modules"=>mods,"constants"=>mods.keys}
      scan = Chain::ReaderPaths.new(table,late).index(root,Class.new { def resolve(...) = nil; def invariant(...) = nil }.new).load_facts(table,root)
      graph = Chain::Graph.new
      id,field = "m:::Shop#run","v:::Shop@price"
      [id,field].each { |k| graph.add(k,:outside,stop: :call_result) }
      scan.cohort = Set[id]
      inv = {id=>[:untyped,nil],field=>paid ? [:untyped,nil] : [:typed,"::Integer"]}
      copy = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv))
      assert_equal :single_use,scan.audit[id] if leaf=="external"
      assert_nil copy.replay([])[id] if paid
      copy.replay(paid ? [field] : [])[id]
    end
  end

  def test_chain
    proof = trial("@price")
    assert_equal Set["nil","::Integer"],proof.types
    assert_equal Set["v:::Shop@price"],proof.products
    assert_equal Set["nil",[:decision,"v:::Shop@price"]],trial("@price",paid:true).types
    assert_nil trial("@price",late:Set[["Shop","cost"]])
    assert_nil trial("@price",child:true)
    assert_nil trial("wrapper")
    assert_nil trial("external")
    assert_nil trial("send(:wrapper)")
  end
end
