# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_baseline"

class ProductBaselineTest < Minitest::Test
  def fixture
    graph = Chain::Graph.new
    src = "m:::Shop#price"
    graph.add(src,:return,stop: :external_call)
    graph.add("p:::Shop#buy(x)",:pass,source: src,requires: [:fixed_definitions,:rbs])
    graph.add("m:::Shop#count",:return,literal: "::Integer")
    graph.add("m:::Shop#tax",:return,source: src,requires: [:free_result])
    graph.add("m:::Shop#bill",:return,source: "m:::Shop#tax")
    graph.add("m:::Shop#due",:return,source: "m:::Shop#tax")
    graph.add("m:::Shop#estimate",:return,source: src)
    graph.add("m:::Shop#estimate",:gate,source: "review:shop")
    graph.add("review:shop",:review,stop: :outside)
    ids = graph.rows.keys - ["review:shop"]
    inventory = ids.to_h { |k| [k,[:untyped,nil]] }
    inventory[src] = [:typed,"::Integer"]
    [[graph,ids,Set.new,Set["review:shop"],[]],inventory]
  end

  def test_product_and_review_are_different
    app = Chain::ProductBaseline.new(*fixture)
    assert_equal 6,app.targets.size
    selected,got,base = Chain::ProductBaseline.measure([app],budget: 3)
    assert_equal 2,base.size
    assert_equal 5,got.size
    assert_equal Set[[0,"review:shop"],[0,"m:::Shop#tax"]],selected
    assert_empty selected & got.keys
    assert_equal Set["m:::Shop#price"],got.fetch([0,"p:::Shop#buy(x)"]).products
    assert_equal Set["::Integer"],got.fetch([0,"m:::Shop#estimate"]).types
    assert_equal Set[[:decision,"m:::Shop#tax"]],got.fetch([0,"m:::Shop#bill"]).types
    assert_equal 1,Chain::ProductBaseline.summary([app])[:unconditional]
    assert_equal 1,Chain::ProductBaseline.summary([app])[:product_A_RBS][[true,true,true]]
  end

  def test_no_credit_for_unknown_or_paid
    data,inventory = fixture
    [[:void,nil],[:interface,nil],[:typed,"::Array[untyped]"],[:typed,"top"],
     [:typed,"::Object | nil"],[:typed,"::BasicObject"],nil].each do |row|
      inventory["m:::Shop#price"] = row
      app = Chain::ProductBaseline.new(data,inventory)
      assert_empty app.seeds
      assert_equal 1,Chain::ProductBaseline.measure([app],budget: 1).last.size
    end
    inventory["m:::Shop#price"] = [:untyped,nil]
    app = Chain::ProductBaseline.new(data,inventory)
    keys,got, = Chain::ProductBaseline.measure([app],budget: 2)
    assert_equal 1,keys.size
    refute got.key?([0,"m:::Shop#tax"])
  end
end

class ProductDispatchTest < Minitest::Test
  def test_each_unresolved_dispatch_is_paid_once
    g = Chain::Graph.new
    g.add("m:Shop#a",:return,literal: "::Integer",requires: [:dispatch])
    g.add("m:Shop#b",:return,source: "m:Shop#a",requires: [:dispatch,:fixed_definitions])
    g.add("m:Shop#c",:memo,source: "m:Shop#b",requires: [:dispatch])
    g.add("m:Shop#c",:gate,source: "review:memo:field")
    ids = g.rows.keys
    g.add("review:memo:field",:review,stop: :outside)
    app = Chain::ProductBaseline.new([g,ids,[],["review:memo:field"],[]],ids.to_h { |id| [id,[:untyped,nil]] })
    assert_empty app.replay([])
    reviews = app.prices.select { |_,kind| kind == :review }.keys
    assert_equal 2,reviews.size
    assert_equal 3,app.replay(reviews).size
    assert_equal 2,app.replay(reviews - ["review:memo:field"]).size
  end
end

require_relative "product_ideals"

class ProductIdealsTest < Minitest::Test
  def setup
    g = Chain::Graph.new
    g.add("m:Shop#price",:return,stop: :receiver)
    g.add("m:Shop#total",:return,source: "m:Shop#price")
    g.add("p:Shop#sell",:pass,stop: :no_visible_call)
    g.add("p:Shop#buy",:pass,stop: :parameter_shape)
    g.add("v:Shop#field",:write,stop: :complex_store)
    g.add("m:Shop#tax",:return,source: "m:Shop#given",requires: [:dispatch])
    g.add("m:Shop#given",:return,stop: :unknown_value)
    @row = [g,g.rows.keys,Set.new,Set.new,[]]
    @inv = g.rows.keys.to_h { |id| [id,[:untyped,nil]] }
    @inv["m:Shop#given"] = [:typed,"::Integer"]
  end

  def test_no_receiver_as_value_without_a
    app = Chain::ProductIdeals.build(@row,@inv,[:receiver],false)
    assert_empty app.replay([])
    app = Chain::ProductIdeals.build(@row,@inv,[:receiver],true)
    assert_equal Set["::Integer"],app.replay([]).fetch("m:Shop#tax").types
    assert_includes app.replay([]).fetch("m:Shop#tax").assumptions,:fixed_definitions
    control = Chain::ProductIdeals.build(@row,@inv,[:receiver],true,seed_product: false)
    refute control.replay([]).key?("m:Shop#tax")
    assert_equal app.targets,control.targets
  end

  def test_named_return_preserves_client_review
    @row.first.rows["m:Shop#total"][0] = @row.first.rows["m:Shop#total"][0].with(requires: [:dispatch])
    app = Chain::ProductIdeals.build(@row,@inv,[:result],false)
    assert_equal [:oracle],app.graph.rows.fetch("m:Shop#price").map(&:kind)
    refute app.replay([]).key?("m:Shop#total")
    assert app.replay(app.prices.key(:review).then { |id| [id] }).key?("m:Shop#total")
  end

  def test_factorial_excludes_direct_oracles_and_preserves_untouched_blockers
    results = {}
    capture_io do
      Chain::ProductIdeals.table([@row],[@inv],0) do |_,axes,_,(paid,got,_)|
        assert_empty paid
        results[axes] = got.keys.map(&:last)
      end
    end
    assert_equal 16,results.size
    results.each { |axes,ids| assert_equal axes.include?(:result) ? ["m:Shop#total"] : [],ids }
    assert_equal :no_visible_call,@row.first.rows["p:Shop#sell"].first.stop
  end
end
