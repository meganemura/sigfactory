# frozen_string_literal: true

require "minitest/autorun"
require_relative "nominal_calls"

class NominalCallsTest < Minitest::Test
  def run_shop(body,late = Set.new,formal: 'x')
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"price"=>["/runbox/app/app/shop.rb",2,"price"]}}}}
    tree = Prism.parse("class Shop\n def price(#{formal}); 1; end\n def run; #{body}; end\nend").value
    scan = Chain::NominalCalls.new(table,late)
    g = Chain::Graph.new
    g.add("m:::Shop#price",:return,literal: "::Integer")
    g.add("p:::Shop#price(x)",:pass,stop: :no_visible_call)
    g.add("m:::Shop#run",:return,stop: :receiver)
    scan.connect([g],tree,[[5,"/app/shop.rb",0]]).first.close.transform_values(&:type)
  end

  def test_expanded_return_binding
    formal = "a, *rest, x, y:, **kw, &block"
    id = "m:::Shop#run"
    result = run_shop('price(1, nil, "hat", y: 2, z: false)',formal: formal)
    assert_equal "::Integer",result[id]
    assert_equal "::String",result["p:::Shop#price(x)"]
    assert_nil run_shop("price(1, y: 2)",formal: formal)[id]
    assert_nil run_shop("price(1, 2)",formal: formal)[id]
    assert_nil run_shop("price(*args, y: 2)",formal: formal)[id]
  end

  def test_explicit_module_receiver
    table = {"constants"=>["Prices"],"modules"=>{"Prices"=>{"class"=>false,
      "itself"=>["<Prices>"],"own"=>{"price"=>["/runbox/app/shop.rb",2,"price"]}}}}
    check = lambda do |body,late|
      tree = Prism.parse("module Prices\n def self.price; 1; end\n def self.run; #{body}; end\nend").value
      scan = Chain::NominalCalls.new(table,late)
      g = Chain::Graph.new
      g.add("m:::Prices.price",:return,literal: "::Integer")
      g.add("m:::Prices.run",:return,stop: :receiver)
      scan.connect([g],tree,[[5,"/shop.rb",0]]).first.close["m:::Prices.run"]&.type
    end
    assert_equal "::Integer",check.call("Prices.price",Set.new)
    assert_nil check.call("self.price",Set.new)
    assert_nil check.call("Prices.price",Set[["Prices","price"]])
  end

  def test_result_and_actual
    results = run_shop('price("item")')
    assert_equal "::Integer",results["m:::Shop#run"]
    assert_equal "::String",results["p:::Shop#price(x)"]
    assert_nil run_shop("price(1,2)")["m:::Shop#run"]
    assert_nil run_shop("price(1)",Set[["Shop","price"]])["m:::Shop#run"]
    assert_nil run_shop("other.price(2); price(1)")["p:::Shop#price(x)"]
    assert_nil run_shop("price(value)")["p:::Shop#price(x)"]
    assert_nil run_shop("price(1) { break false }")["m:::Shop#run"]
  end
end
