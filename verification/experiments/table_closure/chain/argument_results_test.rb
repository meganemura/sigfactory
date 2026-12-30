# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "argument_results"

class ArgumentResultsTest < Minitest::Test
  def trial(expr,signature="x",body="x",late:Set.new)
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
      shop = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      scan = Chain::ArgumentResults.new({"modules"=>{"Shop"=>shop},"constants"=>["Shop"]},late).index(dir,nil)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      input = "p:::Shop#run(input)"
      ids = [id,input,"m:::Shop#pick","m:::Shop#wrap"]
      ids.each { |k| graph.add(k,:outside,stop: :call_result) }
      inv = ids.to_h { |k| [k,[:untyped,nil]] }.merge(input=>[:typed,"::Symbol"])
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inv)
      scan.apply(model).replay([])[id]
    end
  end

  def test_contexts
    assert_equal Set["::Integer","::String"],trial("input ? pick(1) : pick('x')").types
    proof = trial("wrap(input)")
    assert_equal Set["::Symbol"],proof.types
    assert_equal Set["p:::Shop#run(input)"],proof.products
    assert_equal Set["::Integer"],trial("pick(pick(1))").types
    assert_nil trial("pick(1)","x","x = false; x")
    assert_nil trial("pick(input).missing(1)")
    assert_equal Set["::Symbol"],trial("pick(input)","x","tmp = x; tmp").types
    assert_nil trial("pick(1)",late:Set[["Shop","pick"]])
  end

  def test_shape
    assert_equal Set["::String"],trial("pick(unknown, x: 'a')","y, x:").types
    assert_equal Set["nil"],trial("pick(1)","y, x: nil").types
    assert_equal Set["::Integer"],trial("pick('a',1)","*rest,x").types
    assert_nil trial("pick(1)","y, x: unknown")
    assert_nil trial("pick(*input)")
    assert_nil trial("pick(**input)","x:")
    assert_nil trial("pick(1,2)")
    assert_nil trial("pick(1)","x","binding; x")
  end
end
