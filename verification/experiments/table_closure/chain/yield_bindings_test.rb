# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "yield_bindings"

class YieldBindingsTest < Minitest::Test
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
      scan = Chain::YieldBindings.new({"modules"=>{"Shop"=>shop,"Kernel"=>kernel},"constants"=>["Shop"]},late).index(dir,nil)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      ids = [id,"m:::Shop#give"]
      ids.each { |k| graph.add(k,:outside,stop: :call_result) }
      inv = ids.to_h { |k| [k,[:untyped,nil]] }
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inv)
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_positions
    assert_equal Set["::String"],trial("give { |x,y| y }",source:"yield 1, 'x'")
    assert_equal Set["::String"],trial("give { _2 }",source:"yield 1, 'x'")
    assert_equal Set["::Integer"],trial("give { it }")
    assert_equal Set["nil"],trial("give { |x| x }",source:"yield")
    assert_equal Set["::Integer"],trial("give { |x| next x }")
    assert_nil trial("give { |x,y| y }",source:"yield [1,'x']")
    assert_nil trial("give { |x,| x }",source:"yield [1,2]")
    assert_nil trial("give { |x| x=false; x }")
  end

  def test_scope
    assert_equal Set["::Integer"],trial("x='outer'; give { |x| x }")
    assert_equal Set["::String"],trial("x='outer'; give { |y| x }")
    assert_nil trial("x='outer'; give { |x| x }",late:Set[["Shop","give"]])
    assert_nil trial("x='outer'; give { |y| x=false; x }")
    assert_nil trial("x='outer'; give { |y| binding; x }")
    assert_equal Set["::Symbol"],trial("give { |n| n }",source:"x=:ok; yield x")
  end
end
