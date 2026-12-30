# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "yield_relays"

class YieldRelaysTest < Minitest::Test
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
      scan = Chain::YieldRelays.new({"modules"=>{"Shop"=>shop,"Proc"=>{"objects"=>["Proc"],"methods"=>{"call"=>0}},"Kernel"=>kernel},"constants"=>["Shop"]},late).index(dir,nil)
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

  def test_relay
    assert_equal Set["::Integer","nil"],trial("give { |x| x }",source:"if flag; b.call(2); end")
    assert_equal Set["::Symbol"],trial("give { |x| x }",source:"relay(&b)")
    assert_equal Set["::Shop"],trial("give { |x| x }",source:"self.then(&b)")
    assert_nil trial("give { |x| x }",source:"self.then(&b)",late:Set[["Shop","then"]])
    assert_equal Set["::String"],trial("s='ok'; give { |x| s }",source:"relay(&b)")
    assert_nil trial("give { |x| x }",source:"b = other; b.call(2)")
    assert_nil trial("give { |x| x }",source:"b.call(2)",late:Set[["Proc","call"]])
    assert_nil trial("give { break 1 }",source:"relay(&b)")
  end
end
