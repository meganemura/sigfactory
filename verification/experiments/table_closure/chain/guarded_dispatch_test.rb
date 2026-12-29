# frozen_string_literal: true

require "minitest/autorun"
require_relative "guarded_dispatch"

class GuardedDispatchTest < Minitest::Test
  def test_nominal_guard_still_accepts_overrides
    table = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"sell"=>["shop.rb",1,"sell"]}}}
    lookup = -> { Chain::GuardedDispatch.lookup(table,Set["::Shop"],"sell") }
    assert_equal :direct,lookup.call
    table["Market"] = {"objects"=>["Market","Shop"],"methods"=>{}}
    assert_equal :inherited,lookup.call
    table["Market"]["methods"]["sell"] = ["market.rb",1,"sell"]
    assert_equal :multiple,lookup.call
    table["Market"]["methods"]["sell"] = 0
    assert_equal :opaque,lookup.call
    table["Shop"]["methods"]["sell"] = 0
    assert_equal :base_opaque,lookup.call
    assert_equal :missing,Chain::GuardedDispatch.lookup(table,Set["::Shop","nil"],"sell")
    assert_equal :no_candidate,Chain::GuardedDispatch.lookup(table,nil,"sell")
  end
end
