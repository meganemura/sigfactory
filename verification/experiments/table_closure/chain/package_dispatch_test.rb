# frozen_string_literal: true

require "minitest/autorun"
require_relative "package_dispatch"

class PackageDispatchTest < Minitest::Test
  def test_same_name_requires_owner_and_side
    scan = Chain::PackageDispatch.new
    table = {"Shop"=>{"itself"=>["<Shop>"],"own"=>{"price"=>["shop.rb",2,"price"]}},
             "String"=>{"objects"=>["String"],"methods"=>{"price"=>["string.rb",2,"price"]}}}
    index = Set[["::Shop",true,"price"]]
    check = ->(src) { scan.candidate(Prism.parse(src).value.statements.body.first,table,index) }
    assert_equal :signed,check.call("Shop.price")
    assert_equal :other,check.call("'cart'.price")
    assert_equal :unknown,check.call("@cart.price")
    assert_equal :no_chain,check.call("Cart.price")
    index.replace([["::Shop",false,"price"]])
    assert_equal :other,check.call("Shop.price")
  end
end
