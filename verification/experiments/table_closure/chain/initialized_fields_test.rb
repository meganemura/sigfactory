# frozen_string_literal: true

require "minitest/autorun"
require_relative "initialized_fields"

class InitializedFieldsTest < Minitest::Test
  def run_shop(body,extra = "",late = Set.new)
    source = "class Shop\n def initialize; #{body}; end\n #{extra}\nend"
    tree = Prism.parse(source).value
    methods = {"initialize"=>["/runbox/app/shop.rb",2,"initialize"]}
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}}
    scan = Chain::FieldArguments.new(table,late)
    graph = Chain::Graph.new
    id = "v:::Shop@cost"
    graph.add(id,:write,stop: :complex_store)
    row = scan.apply([graph],tree,[[5,"/shop.rb",0]],nil)
    row.first.rows[id].first
  end

  def test_forward_and_join
    edge = run_shop("x = 1; @cost = x")
    assert_equal "::Integer",edge.literal
    assert_includes edge.requires,:after_initialization
    assert_equal "::Integer",run_shop("@cost = flag ? 1 : 2").literal
    assert_nil run_shop("@cost = flag ? 1 : nil").literal
  end

  def test_missing_and_replaced
    assert_nil run_shop("@cost = 1 if flag").literal
    assert_nil run_shop("return if flag; @cost = 1").literal
    assert_nil run_shop("@cost = 1","def reset; @cost = nil; end").literal
    assert_nil run_shop("@cost = 1","attr_writer :cost").literal
    assert_nil run_shop("@cost = 1","",Set[["Shop","initialize"]]).literal
  end

  def competing(shop: %w[Shop BasicObject],other: %w[Other BasicObject],line: 5,body: "@cost = nil")
    code = "class Shop\n def initialize; @cost = 1; end\nend\nclass Other\n def reset; #{body}; end\nend"
    mods = {
      "Shop"=>{"class"=>true,"objects"=>shop,"methods"=>{"initialize"=>["/runbox/app/shop.rb",2,"initialize"]}},
      "Other"=>{"class"=>true,"objects"=>other,"methods"=>{"reset"=>["/runbox/app/shop.rb",line,"reset"]}}
    }
    scan = Chain::FieldArguments.new({"constants"=>mods.keys,"modules"=>mods},Set.new)
    graph = Chain::Graph.new
    id = "v:::Shop@cost"
    graph.add(id,:write,stop: :complex_store)
    scan.apply([graph],Prism.parse(code).value,[[7,"/shop.rb",0]],nil).first.rows[id].first.literal
  end

  def test_store_ownership
    assert_equal "::Integer",competing
    assert_nil competing(shop: %w[Shop Other BasicObject])
    assert_nil competing(other: %w[Other Shop BasicObject])
    assert_nil competing(other: %w[Other])
    assert_nil competing(line: 6)
    assert_nil competing(body: "target.instance_eval { @cost = nil }")
  end
end
