# frozen_string_literal: true

require "minitest/autorun"
require_relative "join_guards"

class JoinGuardsTest < Minitest::Test
  def test_check_at_join_does_not_type_input
    g = Chain::Graph.new
    g.add("a",:pass,stop: :outside)
    g.add("b",:pass,source:"a")
    g.add("b",:return,literal:"::Integer")
    g.add("c",:return,source:"b")
    table = Chain::JoinGuards.new([g,g.rows.keys,Set.new,Set.new,[]]).cut
    assert_equal ["b"],table.guards
    refute table.values.key?("a")
    assert_equal Set["b","c"],table.support.fetch("b")
  end
end
