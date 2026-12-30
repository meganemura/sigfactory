# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "normal_results"

class NormalResultsTest < Minitest::Test
  OUT = "m:::Shop#run"
  ARG = "p:::Shop#run(x)"
  def trial(body,callee: "nil",late: Set.new,input: nil)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      file = "/app/shop.rb"
      File.write(root+file,"class Shop\n def run(x); #{body}; end\n def helper(a); #{callee}; end\nend")
      methods = {"run"=>["/runbox/app"+file,2,"run"],"helper"=>["/runbox/app"+file,3,"helper"]}
      info = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      scan = Chain::NormalResults.new({"modules"=>{"Shop"=>info},"constants"=>["Shop"]},late)
      scan.index(root,nil)
      g = Chain::Graph.new
      [OUT,ARG].each { |id| g.add(id,:outside,stop: :unknown) }
      model = Chain::ProductBaseline.new([g,[OUT,ARG],[],[],[]],
        {OUT=>[:untyped,nil],ARG=>input ? [:typed,input] : [:untyped,nil]})
      scan.apply(model).replay([])[OUT]
    end
  end

  def test_unobserved_inputs
    assert_equal Set["::Integer","nil"],trial("if x; 42; end").types
    assert_equal Set["false","nil","::Integer"],trial("x && 1").types
    assert_nil trial("x || 1")
    assert_nil trial("return x if x; 1")
    assert_nil trial("begin; 1; ensure; return x; end")
    assert_nil trial("begin; 1; rescue; x; end")
  end

  def test_caller
    assert_equal Set["::String"],trial("helper(x)",callee:"'ok'").types
    assert_nil trial("helper(x)",callee:"a")
    assert_nil trial("helper(x)",late:Set[["Shop","helper"]])
    assert_nil trial("helper(x) { break x }")
    assert_nil trial("helper(x)",callee:"helper(a)")
  end

  def test_local
    assert_equal Set["::Integer","::String"],trial("v=0; v='s' if x; v").types
    assert_equal Set[ARG],trial("v=x; v",input:"::Integer").products
    assert_nil trial("v=1; helper(x) { v=x }; v")
  end
end
