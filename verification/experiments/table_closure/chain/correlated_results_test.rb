# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "correlated_results"

class CorrelatedResultsTest < Minitest::Test
  def trial(expr,source:"yield 1",late:Set.new)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb",<<~SRC)
        class Shop
          def run(flag); #{expr}; end
          def give; #{source}; end
        end
      SRC
      path = "/runbox/app/app/shop.rb"
      methods = {"run"=>[path,2,"run"],"give"=>[path,3,"give"]}
      shop = {"class"=>true,"objects"=>%w[Shop Kernel],"methods"=>methods}
      kernel = {"methods"=>{"tap"=>["<internal:kernel>",89,"tap"],"then"=>["<internal:kernel>",121,"then"]}}
      scan = Chain::CorrelatedResults.new({"modules"=>{"Shop"=>shop,"Kernel"=>kernel},"constants"=>["Shop"]},late).index(dir,nil)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      ids = [id,"m:::Shop#give"]
      ids.each { |k| graph.add(k,:outside,stop: :call_result) }
      inv = ids.to_h { |k| [k,[:untyped,nil]] }
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inv)
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_correlated_exits
    assert_equal Set["::Integer","::String"],trial("return 1 if flag; return 'x' unless flag; opaque")
    assert_equal Set["::Integer","nil"],trial("x = flag ? 1 : opaque; x if flag")
    assert_equal Set["::Integer","nil"],trial("x = opaque; return 1 if x; opaque if x")
    assert_nil trial("return 1 if flag; flag = opaque; return 'x' unless flag; opaque")
    assert_nil trial("return 1 if flag; binding; return 'x' unless flag; opaque")
    assert_nil trial("return 1 if flag; return opaque unless flag; 2")
    assert_nil trial("return 1 if opaque; return 'x' unless opaque; opaque")
  end
end
