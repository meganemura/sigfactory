# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "producer_frames"

class ProducerFramesTest < Minitest::Test
  def trial(expr,signature="x",body="x",late:Set.new,paid:false)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb",<<~SRC)
        class Shop
          def run(input); #{expr}; end
          def pick(#{signature}); #{body}; end
          def wrap(x); pick(x); end
        end
      SRC
      methods = %w[run pick wrap].map.with_index { |name,i| [name,["/runbox/app/app/shop.rb",i+2,name]] }.to_h
      methods["cost"] = 0
      shop = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      scan = Chain::ProducerFrames.new({"modules"=>{"Shop"=>shop},"constants"=>["Shop"]},late).index(dir,Class.new { def resolve(...) = nil; def invariant(...) = nil }.new)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      input = "p:::Shop#run(input)"
      ids = [id,input,"m:::Shop#pick","m:::Shop#wrap"]
      ids.each { |k| graph.add(k,:outside,stop: :call_result) }
      inv = ids.to_h { |k| [k,[:untyped,nil]] }.merge(input=>[:typed,"::Symbol"])
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inv)
      scan.cohort = Set[id]
      copy = scan.apply(model)
      fees = copy.prices.select { |_,kind| kind==:external }.keys
      assert_equal 1,fees.size if paid
      copy.replay(paid ? fees : [])[id]
    end
  end

  def test_producers
    assert_equal Set["::Symbol"],trial("wrap(pick(input))").types
    assert_equal Set["::Integer"],trial("pick(missing)","x","1").types
    assert_nil trial("pick(missing)")
    assert_nil trial("pick(cost)")
    assert trial("pick(cost)","x","input_flag = true; input_flag ? x : x",paid:true)
    assert_nil trial("pick(cost).missing")
    assert_nil trial("pick(cost, 2)","x","1")
    assert_nil trial("pick(cost)",late:Set[["Shop","cost"]])
    assert_nil trial("pick(1)")
  end
end
