# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "implicit_frames"

class ImplicitFramesTest < Minitest::Test
  def trial(expr,late:Set.new,relay:"pick(...)",signature:"x")
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      path = "/runbox/app/app/shop.rb"
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run(input); #{expr}; end
          def relay(...); #{relay}; end
          def pick(#{signature}); x; end
        end
      SRC
      methods = %w[run relay pick].map.with_index { |name,i| [name,[path,i+2,name]] }.to_h
      shop = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      scan = Chain::ImplicitFrames.new({"modules"=>{"Shop"=>shop},"constants"=>["Shop"]},late).index(root,nil)
      id = "m:::Shop#run"
      scan.cohort = Set[id]
      graph = Chain::Graph.new
      inv = {id=>[:untyped,nil],"p:::Shop#run(input)"=>[:typed,"::Symbol"]}
      inv.each_key { |k| graph.add(k,:outside,stop: :call_result) }
      scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv)).replay([])[id]
    end
  end

  def test_callers
    proof = trial("a=input; relay(a)")
    assert_equal Set["::Symbol"],proof.types
    assert_equal Set["p:::Shop#run(input)"],proof.products
    assert_equal Set["::Integer","::String"],trial("input ? relay(*[1]) : relay('x')").types
    assert_equal Set["::Integer"],trial("relay(x: 1)",signature:"x:").types
  end

  def test_barriers
    assert_nil trial("relay(*input)")
    assert_nil trial("relay(1)",late:Set[["Shop","pick"]])
    assert_nil trial("relay(1)",relay:"pick(2,...)")
    assert_nil trial("relay(1)",relay:"instance_exec { pick(...) }")
  end
end
