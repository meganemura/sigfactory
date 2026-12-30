# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "packet_results"

class PacketResultsTest < Minitest::Test
  def trial(calls,body:"flag ? x.count : x.name",late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def price(x,flag=true); #{body}; end
          def run; #{calls}; end
        end
      SRC
      path = "/runbox/app/app/shop.rb"
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"price"=>[path,2,"price"]}},
        "Integer"=>{"class"=>true,"objects"=>["Integer"],"methods"=>{"count"=>0}},
        "String"=>{"class"=>true,"objects"=>["String"],"methods"=>{"name"=>0}}}
      pins = Chain::FixedContracts.allocate
      def pins.resolve(host,side,msg,n,**)
        [Set["::#{host}"],[msg]] if !side && n.zero?
      end
      scan = Chain::PacketResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      id = "m:::Shop#price"
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: :call_result)
      inv = {id=>[:untyped,nil]}
      model = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv))
      refute model.replay([]).key?(id)
      @status = scan.audit[id]
      @outcomes = scan.outcomes[id]
      model.replay(model.prices.select { |_,v| v==:review }.keys)[id]
    end
  end

  def test_distinct_calls
    proof = trial("price(1); price('x',false)")
    refute_nil proof,@status.inspect
    assert_equal Set["::String","::Integer"],proof.types
    assert_equal 1,proof.decisions.size
    assert_includes proof.assumptions,:rbs
    assert_nil trial("price(1); price('x',true)")
    assert_nil trial("price(1); price(unknown,false)")
    assert_nil trial("price(unknown,false); price(1)")
    assert_equal({complete:1,producer:1},@outcomes.tally)
  end

  def test_veto
    assert_nil trial("price(1); send(:price, 'x',false)")
    assert_nil trial("price(1)",late:Set[["Shop","price"]])
    assert_nil trial("price(1)",body:"flag=false; flag ? x.count : x.name")
    assert_nil trial("")
  end
end
