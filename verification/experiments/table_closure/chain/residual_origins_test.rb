# frozen_string_literal: true

require "minitest/autorun"
require_relative "residual_origins"

class ResidualOriginsTest < Minitest::Test
  def test_diamond_and_receiver
    g = Chain::Graph.new
    g.add("a",:write,stop: :expression)
    %w[b c].each do |key|
      g.add(key,:write,source: "a")
      g.add("d",:write,source: key)
    end
    g.add("e",:return,source: "d",requires: [:free_result])
    raw = Chain::GuardTable.new([g,%w[a b c d e],nil,nil,[]]).propagate
    assert_equal [["a",0,:expression]], Chain::ResidualOrigins.trace(g,raw,"d")
    assert_equal [["e",0,:call_result]], Chain::ResidualOrigins.trace(g,raw,"e")
  end
end
