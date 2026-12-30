# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "block_completion"

class BlockCompletionTest < Minitest::Test
  def trial(expr,source:"yield 1",late:Set.new)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{expr}; end
          def give; #{source}; end
        end
      SRC
      path = "/runbox/app/app/shop.rb"
      methods = {"native"=>0,"run"=>[path,2,"run"],"give"=>[path,3,"give"]}
      shop = {"class"=>true,"objects"=>%w[Shop Kernel],"methods"=>methods}
      kernel = {"methods"=>{"tap"=>["<internal:kernel>",89,"tap"],"then"=>["<internal:kernel>",121,"then"]}}
      scan = Chain::BlockCompletion.new({"modules"=>{"Shop"=>shop,"Kernel"=>kernel},"constants"=>["Shop"]},late).index(dir,nil)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      ids = [id,"m:::Shop#give"]
      ids.each { |k| graph.add(k,:outside,stop: :call_result) }
      inv = ids.to_h { |k| [k,[:untyped,nil]] }
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inv)
      scan.cohort = Set[id]
      copy = scan.apply(model)
      @external = copy.prices.values.count(:external)
      @free = copy.replay([])[id]
      copy.replay([ids.last])[id]&.types
    end
  end

  def test_new_external_must_be_shared
    assert_nil trial("native { next 1 }")
    assert_equal 0,@external
  end

  def test_distinct_exits
    fee = [:decision,"m:::Shop#give"]
    assert_equal Set[fee,"::String","nil"],trial("give { return if flag; break 'x' }")
    assert_nil @free
    assert_equal Set[fee],trial("give { next 42 }")
    assert_equal Set[fee],trial("give { give { break 1 } }")
    assert_equal Set["nil","::Integer"],trial("give { return if flag }; 1")
    assert_equal Set["nil","::Integer"],@free.types
    assert_nil trial("give { return unknown }; 1")
    assert_nil trial("give { break unknown }")
    assert_nil trial("give { break 1 }",late:Set[["Shop","give"]])
    assert_nil trial("give { next 1 }.give")
    assert_nil trial("give { return if flag }; unknown")
  end
end
