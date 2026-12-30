# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "independent_maps"

class IndependentMapsTest < Minitest::Test
  def trial(expr,source:"yield 1",late:Set.new)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{expr}; end
          def give(&b); #{source}; end
          def relay; yield :item; end
        end
      SRC
      path = "/runbox/app/app/shop.rb"
      methods = {"run"=>[path,2,"run"],"give"=>[path,3,"give"],"relay"=>[path,4,"relay"]}
      shop = {"class"=>true,"objects"=>%w[Shop Kernel],"methods"=>methods}
      kernel = {"methods"=>{"tap"=>["<internal:kernel>",89,"tap"],"then"=>["<internal:kernel>",121,"then"]}}
      scan = Chain::IndependentMaps.new({"modules"=>{"Array"=>{"objects"=>["Array"],"methods"=>{"map"=>0,"count"=>0}},"Shop"=>shop,"Proc"=>{"objects"=>["Proc"],"methods"=>{"call"=>0}},"Kernel"=>kernel},"constants"=>["Shop"]},late).index(dir,nil)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      ids = [id,"m:::Shop#give"]
      ids.each { |k| graph.add(k,:outside,stop: :call_result) }
      inv = ids.to_h { |k| [k,[:untyped,nil]] }
      scan.cohort = Set[id]
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inv)
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_exits
    assert_equal Set["::Integer","nil"],trial("[opaque].count { |x| break if x; unknown(x) }")
    assert_nil trial("[opaque].count { |x| break x }")
    assert_equal Set["::Array[::Integer]"],trial("[opaque].map { |x| side_effect(x); 1 }")
    assert_equal Set["::Array[::Integer]", "false"],trial("[opaque].map { |x| break false if x; 1 }")
    assert_nil trial("[opaque].map { |x| x }")
    assert_nil trial("[opaque].map { |x| next x if flag; 1 }")
    assert_nil trial("[opaque].map { 1 }",late:Set[["Array","map"]])
  end
end
