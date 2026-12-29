# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_sources"

class CallbackSourcesTest < Minitest::Test
  def test_trail_cannot_be_dropped
    scan = Chain::CallbackSources.new
    key = ["::Shop",false,"total"]
    path = ->(s) { scan.path(Prism.parse(s).value.statements.body.first,key) }
    direct = path.call("@cart")
    assert_equal :slot,direct.first
    assert_equal [:slot,direct[1],[:prices]],path.call("@cart.prices")
    assert_equal [:constant,"Shop",[:new]],path.call("Shop.new")
    assert_equal [:self_send,nil,[:prices]],path.call("cart.prices")
  end
end
