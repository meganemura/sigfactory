# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "ordered_records"

class OrderedRecordsTest < Minitest::Test
  def trial(args,params,body,late:Set.new,direct:false)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb","class Shop\n def run; #{direct ? body : "pick(#{args})"}; end\n def pick(#{params}); #{body}; end\nend")
      path = "/runbox/app/app/shop.rb"
      methods = {"run"=>[path,2,"run"],"pick"=>[path,3,"pick"]}
      shop = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      hash = {"class"=>true,"objects"=>["Hash"],"methods"=>{"[]"=>0,"fetch"=>0,"default"=>0,"dig"=>0,"merge"=>0,"[]="=>0}}
      pins = Chain::FixedContracts.allocate
      scan = Chain::OrderedRecords.new({"modules"=>{"Shop"=>shop,"Hash"=>hash},"constants"=>["Shop"]},late).index(dir,pins)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      scan.cohort = Set[id]
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_fresh
    assert_equal Set["::Hash[::Symbol, ::Integer]"],trial("","","{x: opaque, **{x: 1}}",direct:true)
    assert_nil trial("","","{x: 1, **opaque}",direct:true)
    assert_nil trial("","","{x: 1, **{x: opaque}}",direct:true)
  end

  def test_order
    assert_equal Set["false"],trial("**{x: 1}, x: false","x:","x")
    assert_equal Set["::Integer"],trial("x: false, **{x: 1}","x:","x")
    assert_nil trial("x: 1, **unknown","x:","x")
    assert_equal Set["false"],trial("","","{x: 1}.merge(x: false)[:x]")
    assert_nil trial("","","{x: 1}.merge(x: false)[:x]",late:Set[["Hash","merge"]])
    assert_equal Set["::Integer"],trial("","","h={x: false}; h[:x]=1; h[:x]")
    assert_nil trial("","","h={x: false}; change(h); h[:x]")
    assert_nil trial("","","h={x: false}; h[:x]=1; h[:x]",late:Set[["Hash","[]="]])
  end
end
