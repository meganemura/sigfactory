# frozen_string_literal: true

require "minitest/autorun"
require_relative "reverse_boundaries"

class ReverseBoundariesTest < Minitest::Test
  def test_gate_transitivity_and_exclusions
    g = Chain::Graph.new
    g.add("p:x",:pass,stop: :outside)
    g.add("m:a",:return,source:"p:x")
    g.add("m:a",:gate,source:"review")
    g.add("p:b",:pass,source:"m:a")
    g.add("m:c",:return,source:"m:c")
    g.add("m:d",:return,source:"p:x",requires:[:free_result])
    g.add("m:e",:return,source:"p:x")
    g.add("m:e",:return,literal:"nil")
    [true,false].each do |clear|
      known = clear ? Set["review"] : Set.new
      joined = Chain::ReverseBoundaries.groups(g,g.rows.keys.to_set,known,joins: true)
      assert_equal true,joined.fetch("p:x").fetch("m:e")
      assert_equal({"p:x"=>{"m:a"=>clear,"p:b"=>clear}},
                   Chain::ReverseBoundaries.groups(g,g.rows.keys.to_set,known))
    end
  end
end
