# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "abrupt_callees"

class AbruptCalleesTest < Minitest::Test
  def trial(expr,helper:"raise",late:Set.new,override:false,field:false,paid:[])
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb","class Shop\n def run; #{expr}; end\n def stop; #{helper}; end\n def fail_now; stop; end\n def self.stop; raise; end\nend")
      path = "/runbox/app/app/shop.rb"
      methods = {"stop"=>[path,3,"stop"],"fail_now"=>[path,4,"fail_now"],"run"=>[path,2,"run"]}
      methods["raise"] = [path,9,"raise"] if override
      shop = {"itself"=>["<Shop>","Kernel"],"own"=>{"stop"=>[path,5,"stop"]},"class"=>true,"objects"=>%w[Shop Kernel],"methods"=>methods}
      kernel = {"methods"=>{"raise"=>0,"fail"=>0}}
      klass = field ? Chain::AbruptCallees::Fields : Chain::AbruptCallees
      pins = Object.new
      def pins.resolve(*) = nil
      def pins.invariant(*) = nil
      scan = klass.new({"modules"=>{"Object"=>{},"Shop"=>shop,"Kernel"=>kernel},"constants"=>["Shop"]},late).index(dir,pins)
      g = Chain::Graph.new
      id = "m:::Shop#run"
      ids = [id,"v:::Shop@cache"]
      ids.each { |k| g.add(k,:outside,stop: :call_result) }
      model = Chain::ProductBaseline.new([g,ids,[],[],[]],ids.to_h { |k| [k,[:untyped,nil]] })
      out = scan.apply(model)
      out.replay(paid & out.prices.keys)[field ? ids.last : id]&.types
    end
  end

  def test_exits
    assert_equal Set["::Integer"],trial("flag ? ::Shop.stop : 1")
    assert_nil trial("flag ? ::Shop.stop : 1",late:Set[["Shop","stop"]])
    assert_equal Set["::Integer"],trial("return 1 if good; fail_now; unknown")
    assert_equal Set["::String"],trial("stop; rescue; 'ok'")
    assert_nil trial("stop")
    assert_nil trial("flag ? stop : 1",helper:"raise; rescue; 'value'")
    assert_nil trial("flag ? stop : 1",helper:"raise; ensure; return false")
    assert_nil trial("flag ? stop : 1",helper:"return if good; raise")
    assert_nil trial("flag ? stop : 1",helper:"stop")
    assert_nil trial("flag ? stop : 1",override:true)
    assert_nil trial("flag ? stop : 1",late:Set[["Shop","stop"]])
  end

  def test_store
    fee = ["review:storage:v:::Shop@cache"]
    rhs = "@cache = good ? stop : 1; nil"
    assert_equal Set["nil","::Integer"],trial(rhs,field:true,paid:fee)
    assert_nil trial(rhs,field:true)
    assert_nil trial(rhs,field:true,paid:fee,helper:"raise; rescue; false")
    assert_nil trial("@cache=stop; nil",field:true,paid:fee)
  end
end
