# frozen_string_literal: true

require "minitest/autorun"
require_relative "inherited_fields"

class InheritedFieldsTest < Minitest::Test
  class Shop < Chain::InheritedFields
    def setup_reader(code,macro)
      scan(Prism.parse("class Base; #{code}; end").value)
      @reader_fields = macro ? {["Base","price"]=>"v:::Base@price"} : {}
      @key = ["::Shop",false,"show"]
      @needs = Set.new
      @dynamic = Set.new
      @signatures = []
      @premises = @proofs = {}
      @locations = [[1,"/shop.rb",0]]
      @initial_fields = {"v:::Shop@price"=>true}
      @facts = {"v:::Shop@price"=>Set["::Integer"],"v:::Base@price"=>Set["::String"]}
    end

    def read
      catch(:unknown) { dispatch("::Shop",Prism.parse("price").value.statements.body.first) }
    end
  end

  def setup
    @late = Set.new
    @methods = {}
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop","Base"],"methods"=>@methods},
      "Base"=>{"methods"=>{"price"=>["/runbox/app/shop.rb",1,"price"]}}}
    @scan = Shop.new({"modules"=>mods,"constants"=>[]},@late)
    @scan.setup_reader("def price = @price",false)
  end

  def test_explicit
    assert_equal Set["::Integer"],@scan.read
    @late << ["Base","price"]
    assert_nil @scan.inherited_field("::Shop","price")
    @late.clear
    @methods["price"] = 0
    assert_nil @scan.inherited_field("::Shop","price")
  end

  def test_macro
    @scan.setup_reader("attr_reader :price",true)
    assert_nil @scan.read
    @scan.inherited_macro_trial = true
    assert_equal Set["::Integer"],@scan.read
  end
end
