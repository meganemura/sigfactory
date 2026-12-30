# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_slices"

class ProductSlicesTest < Minitest::Test
  A = "p:::Shop#cost(a)"
  B = "p:::Shop#cost(b)"
  OUT = "m:::Shop#cost"
  FIELD = "v:::Shop@cost"

  def run_case(body,field: false)
    tree = Prism.parse("class Shop\n def cost(a,b); #{body}; end\nend").value
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{}}}}
    scan = Chain::ProductSlices.new(table,Set.new).setup(tree,[[5,"/shop.rb",0]],nil)
    g = Chain::Graph.new
    [A,B].each { |id| g.add(id,:pass,stop: :no_visible_call) }
    id = field ? FIELD : OUT
    g.add(id,field ? :write : :return,stop: field ? :complex_store : :control_flow)
    inv = g.rows.keys.to_h { |k| [k,[:untyped,nil]] }
    inv[A] = [:typed,"::Integer"]
    app = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    new_app = scan.apply_slices(app,{id=>[[g.rows[id].first,nil]]})
    assert_empty app.replay([B])
    new_app
  end

  def test_all_exits_and_premises
    app = run_case("return a if a; x=b; x")
    assert_empty app.replay([])
    p = app.replay([B]).fetch(OUT)
    assert_equal Set[A],p.products
    assert_equal Set["::Integer",[:decision,B]],p.types
    assert_equal Set[B],p.decisions
  end

  def test_unknown_exit_does_not_vanish
    assert_empty run_case("return a if a; request.params").replay([B])
    assert_empty run_case("begin; a; rescue; b; end").replay([])
  end

  def test_field_parallel_assignment_and_unset
    app = run_case("@cost,y=a,b",field: true)
    assert_equal Set["::Integer","nil"],app.replay([]).fetch(FIELD).types
    assert_empty run_case("@cost,y=b",field: true).replay([B])
    assert_empty run_case("@cost,y=a,b; @cost,z=b,a",field: true).replay([B])
  end
end

class SuperSliceTest < Minitest::Test
  def result(line)
    tree = Prism.parse("class Store\n def price; 1; end\nend\nclass Shop < Store\n def price; super; end\nend").value
    modules = {"Shop"=>{"class"=>true,"objects"=>["Shop","Store"],
      "methods"=>{"price"=>["/runbox/app/shop.rb",5,"price"]}},
      "Store"=>{"class"=>true,"objects"=>["Store"],
      "methods"=>{"price"=>["/runbox/app/shop.rb",line,"price"]}}}
    scan = Chain::ProductSlices.new({"constants"=>modules.keys,"modules"=>modules},Set.new)
    scan.setup(tree,[[7,"/shop.rb",0]],nil)
    scan.instance_variable_set(:@slices,{})
    scan.enter(["::Shop",false,"price"])
    scan.super_result(ResponseRoute.nodes(tree).grep(Prism::ForwardingSuperNode).first)
  end

  def test_super_requires_the_original_body
    assert_equal "m:::Store#price",result(2)
    assert_nil result(3)
  end
end

class ProductSliceHoldoutTest < Minitest::Test
  def test_true_does_not_expand_bool
    assert_equal Set["bool","nil"],Chain::ProductHoldout.normalize(["true","bool | nil"])
    assert_equal Set["true","nil"],Chain::ProductHoldout.normalize(["true","nil"])
  end
end
