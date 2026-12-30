# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "capture_bounds"

class CaptureBoundsTest < Minitest::Test
  ID = "m:::Shop#run"
  def trial(expr,late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def run; #{expr}; end\nend")
      methods = {"run"=>["/runbox/app/app/shop.rb",2,"run"],"cost"=>0,"tax"=>0}
      mods = {"Shop"=>{"class"=>true,"objects"=>%w[Shop Kernel],"methods"=>methods},"Kernel"=>{"methods"=>{"tap"=>["<internal:kernel>",89,"tap"]}}}
      scan = Chain::CaptureBounds.new({"modules"=>mods,"constants"=>["Shop"]},late).index(root,Class.new { def resolve(...) = nil; def invariant(...) = nil }.new)
      scan.cohort = Set[ID]
      graph = Chain::Graph.new
      graph.add(ID,:outside,stop: :call_result)
      model = scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
      fees = model.prices.keys-[ID]
      fees.each { |f| assert_empty model.replay(fees-[f]) }
      model.replay(fees)[ID]
    end
  end

  def test_cells
    assert_equal Set["::Integer"],trial("x=1; later { puts x }; x").types
    assert_equal Set["::Integer"],trial("x=1; later { |x| x=false }; x").types
    assert_equal Set["::Integer","false"],trial("x=1; tap { x=false }; x").types
    assert_nil trial("x=1; later { x=false }; x")
    assert_nil trial("x=1; tap { x=false }; x",late:Set[["Shop","tap"]])
    assert_nil trial("x=1; tap { x=unknown }; x")
    assert_includes trial("x=1 if flag; tap { x=false }; x").types,"nil"
    assert_equal 1,trial("x=cost(1); tap { x=false }; x").decisions.size
    assert_nil trial("x=1; binding; x")
  end
end
