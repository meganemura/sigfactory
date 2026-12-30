# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_binding"

class ProductBindingTest < Minitest::Test
  ID = "p:::Shop#sell(item)"

  def bind(params,calls,late: Set.new,stop: :parameter_shape)
    tree = Prism.parse("class Shop\n def sell(#{params}); item; end\n def run; #{calls}; end\nend")
    assert tree.success?
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"sell"=>["/runbox/app/shop.rb",2,"sell"]}}}}
    scan = Chain::ProductBinding.new.index(tree.value).verify(table,late,[[5,"/shop.rb",0]])
    g = Chain::Graph.new
    g.add(ID,:pass,stop: stop)
    app = Chain::ProductBaseline.new([g,[ID],[],[],[]],{ID=>[:untyped,nil]})
    result = scan.bind(app)
    assert_empty app.replay([])
    assert_empty result.replay([])
    fees = result.prices.select { |_,k| k == :review }.keys
    [scan.outcomes.fetch(ID),result.replay(fees)[ID]]
  end

  def test_defaults_and_literal_expansions
    [["item=nil","sell; sell(*[3])"],["item: nil","sell; sell(**{item: 3})"],
     ["*others,item","sell(1,nil); sell(2,3)"]].each do |params,calls|
      outcome,proof = bind(params,calls)
      assert_equal :conditional,outcome
      assert_equal Set["nil","::Integer"],proof.types
      assert_equal 1,proof.decisions.size
      assert_includes proof.assumptions,:all_calls
    end
    assert_equal Set["::Integer"],bind("item","sell(*[3])",stop: :argument_shape).last.types
  end

  def test_no_default_only_or_partial_proof
    assert_equal :absent,bind("item=nil","nil").first
    assert_equal :aggregate,bind("*item","sell(1)").first
    assert_nil bind("item: nil","sell; sell(**args)").last
    assert_nil bind("item=nil","sell; sell(*args)").last
    assert_nil bind("item=nil","sell",late: Set[["Shop","sell"]]).last
    assert_nil bind("item=nil","sell; send(:sell,3)").last
    assert_nil bind("item=nil","sell; other.sell(1)").last
  end
end
