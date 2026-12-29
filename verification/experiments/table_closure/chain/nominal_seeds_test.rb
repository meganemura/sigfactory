# frozen_string_literal: true

require "minitest/autorun"
require_relative "nominal_seeds"

class NominalSeedsTest < Minitest::Test
  def setup
    @shop = {"class"=>true,"itself"=>["<Shop>","Class"],"own"=>{}}
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>@shop,"Class"=>{"methods"=>{"new"=>0}}}}
    @late = Set.new
    @scan = Chain::NominalSeeds.new(table,@late,"paid"=>"::String","unknown"=>"untyped")
  end

  def result(text)
    @scan.seed(Prism.parse(text).value.statements.body.first,["::Shop",false,"run"])
  end

  def test_self_and_constants
    assert_equal "::Shop",result("self")
    assert_equal "singleton(::Shop)",result("Shop")
    assert_nil result("Other")
    @shop["class"] = false
    assert_nil result("self")
  end

  def test_normal_new_only
    assert_equal "::Shop",result("Shop.new")
    assert_nil result("Shop.new { break 1 }")
    @shop["own"]["new"] = 0
    assert_nil result("Shop.new")
    @shop["own"].clear
    @late << ["Class","new"]
    assert_nil result("Shop.new")
  end

  def test_known
    assert_equal "::Integer",result("1")
    assert_nil result("external_input")
    assert_equal "::String",@scan.known_type("paid")
    assert_nil @scan.known_type("unknown")
  end

  def test_late
    audit = Chain::LateNames.new
    audit.visit(Prism.parse("class Shop; define_method(:run) {}; define_method(name) {}; end").value,nil,true)
    assert_includes audit.named,["Shop","run"]
    assert_equal 1,audit.leaks[:computed]
  end
end
