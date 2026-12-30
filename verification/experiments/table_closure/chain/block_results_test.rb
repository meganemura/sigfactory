# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "block_results"

class BlockResultsTest < Minitest::Test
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
      methods = {"run"=>[path,2,"run"],"give"=>[path,3,"give"]}
      shop = {"class"=>true,"objects"=>%w[Shop Kernel],"methods"=>methods}
      kernel = {"methods"=>{"tap"=>["<internal:kernel>",89,"tap"],"then"=>["<internal:kernel>",121,"then"]}}
      scan = Chain::BlockResults.new({"modules"=>{"Shop"=>shop,"Kernel"=>kernel},"constants"=>["Shop"]},late).index(dir,nil)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      ids = [id,"m:::Shop#give"]
      ids.each { |k| graph.add(k,:outside,stop: :call_result) }
      inv = ids.to_h { |k| [k,[:untyped,nil]] }
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inv)
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_jump_targets
    assert_equal Set["::Integer"],trial("give { |x| x }")
    assert_equal Set["::String"],trial("give { next 'done' }")
    assert_equal Set["::Integer"],trial("give { next 'done' }",source:"yield; 2")
    assert_equal Set["::String","::Integer"],trial("give { break 'done' if flag }",source:"yield; 2")
    assert_equal Set["::String","::Integer"],trial("give { return 'done' if flag; 1 }")
    assert_equal Set["::Integer"],trial("give { give { break 'inner' }; 1 }")
    assert_equal Set["::Integer","nil"],trial("give { break if flag; 1 }")
  end

  def test_unknown
    assert_nil trial("give { |x| x }",source:"yield unknown")
    assert_nil trial("give { |x| x = false; x }")
    assert_nil trial("give { break unknown }")
    assert_nil trial("give { 1 }",late:Set[["Shop","give"]])
  end

  def test_kernel
    assert_equal Set["::Shop","nil"],trial("tap { give { return nil if flag } }")
    assert_equal Set["::Shop"],trial("tap { give { break 1 } }")
    assert_equal Set["::Shop","nil"],trial("tap { break if flag }")
    assert_equal Set["::String"],trial("self.then { 'value' }")
    assert_nil trial("tap { 1 }",late:Set[["Kernel","tap"]])
  end
end
