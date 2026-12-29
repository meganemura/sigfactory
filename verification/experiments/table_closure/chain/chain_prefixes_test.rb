# frozen_string_literal: true

require "minitest/autorun"
require_relative "chain_prefixes"

class ChainPrefixesTest < Minitest::Test
  def test_shared_head_and_distinct_next_steps
    requests = {"x"=>[["source",%w[items size]],["source",%w[items first]]]}
    key = ->(index,step) { Chain::ChainPrefixes.prefix("review:" + JSON.generate(["x",index,step]),requests) }
    assert_equal key.call(0,0),key.call(1,0)
    refute_equal key.call(0,1),key.call(1,1)
  end
end
