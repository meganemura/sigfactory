# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "helper_stores"

class HelperStoresTest < Minitest::Test
  def trial(leaf,body:"cost; @price",late:Set.new,field_mode:false)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      Dir.mkdir("#{root}/.sigfactory")
      File.write("#{root}/.sigfactory/facts.json",JSON.generate(models:[]))
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{body}; end
          def wrapper; return self.cost; end
          def cost; #{leaf}; end
        end
      SRC
      methods = %w[run wrapper cost].map.with_index { |n,i| [n,["/runbox/app/app/shop.rb",i+2,n]] }.to_h
      methods["external"] = 0
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      table = {"modules"=>mods,"constants"=>mods.keys}
      engine = field_mode ? Chain::HelperStores::Fields : Chain::HelperStores::Returns
      scan = engine.new(table,late).index(root,Class.new { def resolve(...) = nil; def invariant(...) = nil }.new)
      graph = Chain::Graph.new
      id = field_mode ? "v:::Shop@copy" : "m:::Shop#run"
      field = "v:::Shop@price"
      [id,field].each { |k| graph.add(k,:outside,stop: :call_result) }
      scan.cohort = Set[id]
      inv = {id=>[:untyped,nil],field=>[:typed,"::String"]}
      copy = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv))
      assert_nil copy.replay([])[id] if field_mode
      copy.replay(field_mode ? copy.prices.keys - [id] : [])[id]
    end
  end

  def test_field_review
    assert_equal Set["nil","::Integer"],trial("@price = 1",body:"cost; @copy = @price; nil",field_mode:true).types
    assert_nil trial("@price = 1",body:"cost; external; @copy = @price; nil",field_mode:true)
  end

  def test_normal_completion
    assert_equal Set["::Integer"],trial("@price = 1").types
    assert_equal Set["::Integer"],trial("@price = 1",body:"self.cost; return @price").types
    assert_nil trial("return if external; @price = 1")
    assert_nil trial("@price = 1; external")
    assert_nil trial("@price = 1",body:"cost; external; @price")
    assert_nil trial("@price = 1",body:"other.cost; @price")
    assert_nil trial("@price = 1",late:Set[["Shop","cost"]])
    assert_nil trial("@other = 1")
  end
end
