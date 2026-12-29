# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_support"

class EntrySupportTest < Minitest::Test
  def test_joins_require_both_and_sends_stop
    g = Chain::Graph.new
    %w[a b].each do |id|
      g.add(id,:pass,stop: :outside)
      g.add("c",:return,source:id)
    end
    g.add("d",:return,source:"c",requires:[:free_result])
    row = [g,g.rows.keys,Set.new,Set.new,[]]
    assert_equal ["a"],Chain::EntrySupport.propagate(row,["a"]).keys
    both = Chain::EntrySupport.propagate(row,%w[a b])
    assert_equal Set["a","b"],both.fetch("c")
    refute both.key?("d")
  end
end
