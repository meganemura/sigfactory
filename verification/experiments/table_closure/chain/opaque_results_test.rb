# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "opaque_results"

class OpaqueResultsTest < Minitest::Test
  OUT = "m:::Shop#run"
  CALLEE = "m:::Shop#calculate"
  INPUT = "p:::Shop#run(x)"
  FIELD = "v:::Shop@cache"

  def trial(body,paid:[],input:[:untyped,nil],late:Set.new)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb","class Shop\n def run(x); #{body}; end\n def calculate; external; end\nend")
      methods = {"run"=>["/runbox/app/app/shop.rb",2,"run"],"calculate"=>["/runbox/app/app/shop.rb",3,"calculate"]}
      shop = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      scan = Chain::OpaqueResults.new({"modules"=>{"Shop"=>shop},"constants"=>["Shop"]},late)
      scan.index(dir,nil)
      graph = Chain::Graph.new
      ids = [OUT,CALLEE,INPUT,FIELD]
      ids.each { |id| graph.add(id,:outside,stop: :call_result) }
      inv = ids.to_h { |id| [id,[:untyped,nil]] }.merge(INPUT=>input)
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inv)
      scan.apply(model).replay(paid)[OUT]
    end
  end

  def test_copy_does_not_imply_receiver
    type = "::Array[::String | nil] | ::Integer"
    proof = trial("x",input:[:typed,type])
    assert_equal Set[type],proof.types
    assert_equal Set[INPUT],proof.products
    assert_nil trial("x.size",input:[:typed,type])
    assert_nil trial("x",input:[:interface,type])
    assert_nil trial("x",input:[:typed,"::Array[untyped]"])
    assert_nil trial("x.size",paid:[INPUT])
  end

  def test_short_circuit
    assert_equal Set["nil","false",[:decision,CALLEE]],trial("external && calculate",paid:[CALLEE]).types
    assert_nil trial("external && calculate")
    assert_nil trial("external && calculate",paid:[CALLEE],late:Set[["Shop","calculate"]])
  end

  def test_field_bound_requires_decision
    assert_equal Set[[:decision,FIELD]],trial("@cache ||= external",paid:[FIELD]).types
    assert_nil trial("@cache ||= external")
    assert_nil trial("return x if external; @cache ||= external",paid:[FIELD])
    assert_nil trial("@cache ||= external { return x }",paid:[FIELD])
  end
end
