# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "keyword_results"

class KeywordResultsTest < Minitest::Test
  def trial(args,params,body,late:Set.new,signatures:nil)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb","class Shop\n def run; pick(#{args}); end\n def pick(#{params}); #{body}; end\nend")
      path = "/runbox/app/app/shop.rb"
      methods = {"run"=>[path,2,"run"],"pick"=>[path,3,"pick"]}
      shop = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      hash = {"class"=>true,"objects"=>["Hash"],"methods"=>{"[]"=>0,"fetch"=>0,"default"=>0}}
      pins = Chain::FixedContracts.allocate
      if signatures
        methods["pick"] = 0
        types = signatures.map { |s| RBS::Parser.parse_method_type(s) }
        pins.define_singleton_method(:resolve) do |owner,side,name,argc,**opts|
          select(types,argc,**opts) if owner=="Shop" && !side && name=="pick"
        end
      end
      scan = Chain::KeywordResults.new({"modules"=>{"Shop"=>shop,"Hash"=>hash},"constants"=>["Shop"]},late).index(dir,pins)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_named
    assert_equal Set["::String"],trial("x: unknown, **{y: 'ok'}","x:, y:","y")
    assert_equal Set["nil"],trial("x: 1","x:, y: nil","y")
    assert_nil trial("x: 2, **unknown","x:","x")
    assert_nil trial("x: 2, **{x: 3}","x:","x")
    assert_nil trial("x: 2","x:, y:","x")
    assert_nil trial("{x: 2}","x:","x")
  end

  def test_all_compatible_overloads
    signatures = ["(x: ::String) -> ::Integer","(x: ::Integer) -> ::String"]
    assert_equal Set["::Integer","::String"],trial("x: unknown","x:","x",signatures:signatures)
    assert_nil trial("y: 1","x:","x",signatures:signatures)
    assert_nil trial("x: 1","x:","x",signatures:signatures+["(x: ::Integer) -> untyped"])
    assert_nil trial("x: 1","x:","x",signatures:signatures+["(::Hash) -> ::Integer"])
  end

  def test_hash
    assert_equal Set["::Integer"],trial("x: 1","opts","opts[:x]")
    assert_equal Set["::Integer"],trial("x: 1","**opts","opts.fetch(:x)")
    assert_equal Set["nil"],trial("x: 1","x:, **opts","opts[:x]")
    assert_nil trial("x: 1","x:, **opts","opts.fetch(:x)")
    assert_nil trial("x: 1","**opts","opts.clear; opts[:x]")
    assert_nil trial("x: 1","opts","opts[:x]",late:Set[["Hash","[]"]])
    assert_nil trial("x: 1","opts","opts[:z]",late:Set[["Hash","default"]])
  end
end
