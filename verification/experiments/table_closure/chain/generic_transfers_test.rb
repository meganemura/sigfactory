# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "generic_transfers"

class GenericTransfersTest < Minitest::Test
  def trial(expr,signature,late:Set.new,paid:false)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def run(x); #{expr}; end\nend")
      methods = {"run"=>["/runbox/app/app/shop.rb",2,"run"],"pick"=>0}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      mods["Array"] = {"class"=>true,"objects"=>["Array"],"methods"=>{"size"=>0}}
      pins = Chain::FixedContracts.allocate
      def pins.invariant(...) = nil
      def pins.resolve(*) = [Set["::Integer"],["size"]]
      pins.define_singleton_method(:resolve) { |*| nil } if paid
      pins.define_singleton_method(:argument_signatures) do |_,_,_,argc,kw|
        types = signature.map { |s| RBS::Parser.parse_method_type(s) }
        matches = select(types,argc,[],keywords:kw,intermediate: :signatures)
        [matches,Set.new,[]] if matches
      end
      scan = Chain::GenericTransfers.new({"modules"=>mods,"constants"=>["Shop"]},late).index(root,pins)
      id,input = "m:::Shop#run","p:::Shop#run(x)"
      scan.cohort = Set[id]
      g = Chain::Graph.new
      [id,input].each { |i| g.add(i,:outside,stop: :call_result) }
      inv = [id,input].to_h { |i| [i,[:untyped,nil]] }
      m = scan.apply(Chain::ProductBaseline.new([g,[id,input],[],[],[]],inv))
      assert_nil m.replay([])[id] if expr.include?("x")
      fees = paid ? m.prices.select { |_,k| k==:external }.keys : []
      assert_nil m.replay([input])[id] if paid
      m.replay([input]+fees)[id]
    end
  end

  def test_dispatch_only
    sig = ["[T] (T) -> ::Array[T]","(nil) -> [ ]"]
    assert_equal Set["::Integer"],trial("pick(1).size",sig).types
    assert_equal 1,trial("pick(1).size",sig,paid:true).decisions.size
    assert_nil trial("pick(1)",sig)
    assert_nil trial("pick(1).size",sig+["(nil) -> void"])
  end

  def test_all_arms
    p = trial("pick(x, y: 1)",["[T] (T, y: T) -> T?", "(::String, y: ::Integer) -> ::Symbol"])
    assert_equal Set[[:decision,"p:::Shop#run(x)"],"nil","::Integer","::Symbol"],p.types
    assert_includes p.assumptions,:rbs
    assert_nil trial("pick(x)",["[T] (T) -> T","(untyped) -> bool"])
    assert_nil trial("pick(x)",["[T < String] (T) -> T"])
    assert_nil trial("pick(x)",["[T] (T) -> T"],late:Set[["Shop","pick"]])
  end
end
