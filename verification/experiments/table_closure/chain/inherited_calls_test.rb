# frozen_string_literal: true

require "minitest/autorun"
require_relative "inherited_calls"

class InheritedCallsTest < Minitest::Test
  class Shop < Chain::InheritedCalls
    def prepare(code)
      scan(Prism.parse("class Base; def wrapper; #{code}; end; end").value)
      @locations = [[1,"/shop.rb",0]]
      @reader_fields = {}
      @key = ["::Shop",false,"price"]
      @needs = Set.new
      @dynamic = Set.new
      @signatures = []
      @premises = @proofs = {}
      @initial_fields = {}
      @facts = {"m:::Base#wrapper"=>Set["::String"]}
    end

    def read(type)
      catch(:unknown) { dispatch(type,Prism.parse("wrapper").value.statements.body.first) }
    end
  end

  def shop(body)
    mods = {"Base"=>{"methods"=>{"wrapper"=>["/runbox/app/shop.rb",1,"wrapper"]}}}
    %w[Shop Outlet].each do |name|
      mods[name] = {"class"=>true,"objects"=>[name,"Base"],"methods"=>{}}
    end
    Shop.new({"modules"=>mods,"constants"=>[]},Set.new).tap { |s| s.prepare(body) }
  end

  def test_receiver_is_local
    scan = shop("return self if ready; self")
    assert_equal Set["::Shop"],scan.read("::Shop")
    assert_equal Set["::Outlet"],scan.read("::Outlet")
    assert_equal Set["::String"],scan.facts["m:::Base#wrapper"]
  end

  def test_incomplete_exits
    assert_nil shop("wrapper").read("::Shop")
    assert_nil shop("return @missing if ready; self").read("::Shop")
  end
end
