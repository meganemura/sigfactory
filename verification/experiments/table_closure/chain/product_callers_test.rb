# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_callers"

class ProductCallersTest < Minitest::Test
  ID = "p:::Shop#sell(item)"

  def shop(body,late: Set.new,line: 2)
    tree = Prism.parse("class Shop\n def sell(item); item; end\n def run; #{body}; end\nend").value
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"sell"=>["/runbox/app/shop.rb",line,"sell"]}}}}
    scan = Chain::ProductCallers.new.index(tree).verify(table,late,[[5,"/shop.rb",0]])
    g = Chain::Graph.new
    g.add(ID,:pass,stop: :no_visible_call)
    inv = {ID=>[:untyped,nil]}
    row = scan.apply([g,[ID],Set.new,Set.new,[]],inv)
    assert_equal :no_visible_call,g.rows.fetch(ID).first.stop
    [scan.outcomes.fetch(ID),Chain::ProductBaseline.new(row,inv)]
  end

  def test_coverage_check_required_even_with_matching_position
    status,app = shop('sell(3); sell("three")')
    assert_equal :conditional,status
    assert_empty app.replay([])
    keys = app.prices.select { |_,kind| kind == :review }.keys
    assert_equal 1,keys.size
    proof = app.replay(keys).fetch(ID)
    assert_equal Set["::Integer","::String"],proof.types
    assert_includes proof.assumptions,:fixed_definitions
  end

  def test_one_unverified_destination_or_input_blocks_the_whole_binding
    assert_equal :unverified,shop("sell(1); obj.sell(2)").first
    assert_equal :unverified,shop("sell(1)",line: 3).first
    assert_equal :unverified,shop("sell(1)",late: Set[["Shop","sell"]]).first
    assert_equal :unknown,shop("sell(1); sell(params[:x])").first
    assert_equal :indirect,shop("sell(1); send(:sell,2)").first
    assert_equal :absent,shop("nil").first
  end
end

class CallerProofTest < Minitest::Test
  def experiment(constructor: false,override: false)
    name = constructor ? "initialize" : "sell"
    body = constructor ? "Shop.new(42)" : "shop.sell(42)"
    tree = Prism.parse("class Shop\n def #{name}(item); end\n def run(shop); #{body}; end\nend").value
    modules = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"itself"=>["Class"],
      "methods"=>{name=>["/runbox/app/shop.rb",2,name]}},
      "Class"=>{"methods"=>{"new"=>0}}}
    modules["Branch"] = {"class"=>true,"objects"=>["Branch","Shop"],"methods"=>{name=>0}} if override
    table = {"constants"=>["Shop"],"modules"=>modules}
    scan = Chain::ProductCallers.new.index(tree).verify(table,Set.new,[[5,"/shop.rb",0]])
    g = Chain::Graph.new
    id = "p:::Shop##{name}(item)"
    receiver = "p:::Shop#run(shop)"
    g.add(id,:pass,stop: :no_visible_call)
    g.add(receiver,:pass,stop: :no_visible_call)
    inv = {id=>[:untyped,nil],receiver=>[:typed,"::Shop"]}
    app = Chain::ProductBaseline.new(scan.apply([g,inv.keys,[],Set.new,[]],inv),inv)
    app.replay(app.prices.select { |_,kind| kind == :review }.keys)[id]
  end

  def test_receiver_is_a_premise_not_the_value
    proof = experiment
    assert_equal Set["::Integer"],proof.types
    assert_equal Set["p:::Shop#run(shop)"],proof.products
    assert_nil experiment(override: true)
  end

  def test_ordinary_new_passes_the_argument_to_initialize
    proof = experiment(constructor: true)
    assert_equal Set["::Integer"],proof.types
    assert_empty proof.products
  end
end

class CallerCapacityTest < Minitest::Test
  def test_only_complete_families_and_downstream
    graph = Chain::Graph.new
    graph.add("a",:return,stop: :receiver)
    graph.add("b",:write,source: "a")
    graph.add("c",:return,stop: :receiver)
    graph.add("c",:return,stop: :unknown_value)
    graph.add("d",:pass,stop: :parameter_shape)
    ids = graph.rows.keys
    model = Chain::ProductBaseline.new([graph,ids,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] })
    capacity = Chain::ProductOpportunities.bounds([model],budget: 1)
    assert_equal({rows: 1,ceiling: 2,gain: 2},capacity[:call_chains])
    assert_equal 1,capacity[:binding][:gain]
    assert_equal 0,capacity[:expression_flow][:gain]
    assert_empty model.replay([])
  end
end
