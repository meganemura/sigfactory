# frozen_string_literal: true

require "minitest/autorun"
require_relative "opaque_self"

class OpaqueSelfTest < Minitest::Test
  def row(name,parents,methods = {})
    {"class"=>true,"objects"=>[name,*parents],"itself"=>[name,*parents].map { "<#{_1}>" },
     "methods"=>methods,"own"=>methods}
  end

  def test_override_and_missing_source
    methods = {"price"=>["/app/shop.rb",4,"price"]}
    table = {"Shop"=>row("Shop",[],methods),"Branch"=>row("Branch",["Shop"])}
    key = ["::Shop",false,"quote"]
    assert_equal :shared, Chain::OpaqueSelf.new(table).lookup(key,"price")
    assert_equal :shared, Chain::OpaqueSelf.new(table).lookup(["::Shop",true,"quote"],"price")
    table["Branch"]["methods"]["price"] = ["/app/branch.rb",1,"price"]
    assert_equal :divergent, Chain::OpaqueSelf.new(table).lookup(key,"price")
    table["Branch"]["methods"]["price"] = 0
    assert_equal :unknown, Chain::OpaqueSelf.new(table).lookup(key,"price")
  end
end
