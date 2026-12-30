# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "literal_packets"

class LiteralPacketsTest < Minitest::Test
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
      scan = Chain::LiteralPackets.new({"modules"=>{"Shop"=>shop,"Hash"=>hash,"Array"=>hash.merge("objects"=>["Array"])},"constants"=>["Shop"]},late).index(dir,pins)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      scan.cohort = Set[id]
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_projection
    assert_equal Set["::String"],trial("[1,*['ok']]","a","a[-1]")
    assert_equal Set["::Integer"],trial("**{**{a: 1}}","a:","a")
    assert_equal Set["::Integer"],trial("*[1,2]","a,b","a")
    assert_equal Set["::Integer"],trial("{a: 1}","a","a.fetch(:a)")
    assert_nil trial("[1,*more]","a","a[0]")
    assert_nil trial("[1]","a","a.clear; a[0]")
    assert_nil trial("[1]","a","a[0]",late:Set[["Array","[]"]])
    assert_nil trial("a: 1, **{a: 2}","a:","a")
  end
end
