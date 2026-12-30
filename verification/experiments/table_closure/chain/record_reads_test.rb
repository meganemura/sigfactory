# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "record_reads"

class RecordReadsTest < Minitest::Test
  def trial(args,params,body,late:Set.new)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb","class Shop\n def run; pick(#{args}); end\n def pick(#{params}); #{body}; end\nend")
      path = "/runbox/app/app/shop.rb"
      methods = {"run"=>[path,2,"run"],"pick"=>[path,3,"pick"]}
      shop = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      hash = {"class"=>true,"objects"=>["Hash"],"methods"=>{"[]"=>0,"fetch"=>0,"default"=>0,"dig"=>0}}
      pins = Chain::FixedContracts.allocate
      scan = Chain::RecordReads.new({"modules"=>{"Shop"=>shop,"Hash"=>hash},"constants"=>["Shop"]},late).index(dir,pins)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      scan.cohort = Set[id]
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_records
    assert_equal Set["::Integer"],trial("x: 1, y: unknown","x:, y:","x")
    assert_nil trial("x: 1, **unknown","x:, **rest","x")
    assert_equal Set["::Integer"],trial("","","{a: 1}.fetch(:a, unknown)")
    assert_equal Set["::Integer","nil"],trial("","","{}.fetch(:a, flag ? 1 : nil)")
    assert_nil trial("{a: 1}","h","h.fetch(:a, h.clear)")
    assert_equal Set["::Integer"],trial("{a: {b: 1}, x: unknown}","h","h.dig(:a,:b)")
    assert_equal Set["::Symbol"],trial("a: 1","a:, **h","h.fetch(:a,:other)")
    assert_equal Set["nil"],trial("a: 1","**h","h['a']")
    assert_equal Set["::String"],trial("","","h={a: 1, **{a: 'x'}}; h[:a]")
    assert_nil trial("{a: 1}","h","h.clear; h[:a]")
    assert_nil trial("{a: 1, **other}","h","h[:a]")
    assert_nil trial("{a: 1}","h","h[:a]",late:Set[["Hash","[]"]])
  end
end
