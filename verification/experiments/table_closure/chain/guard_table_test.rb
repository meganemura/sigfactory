# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_table"

class GuardTableTest < Minitest::Test
  def solve(g)
    Chain::GuardTable.new([g,g.rows.keys,Set.new,Set.new,[]]).solve
  end

  def test_guard_at_independent_input_and_shared_diamond
    g = Chain::Graph.new
    g.add("a",:return,literal:"::String")
    g.add("a",:return,stop: :outside)
    %w[b c].each do |id|
      g.add(id,:pass,source:"a")
      g.add("d",:pass,source:id)
    end
    assert_equal({"a"=>Set["a","b","c","d"]},solve(g).support)
    g.add("a",:return,literal:"::Integer")
    assert_empty solve(g).values
  end

  def test_no_circular_anchor_or_receiver_conversion
    g = Chain::Graph.new
    g.add("a",:pass,source:"a")
    g.add("b",:return,literal:"true")
    g.add("c",:return,source:"b",requires:[:free_result])
    assert_equal ["b"],solve(g).values.keys
  end
end
