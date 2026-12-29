# frozen_string_literal: true

require "minitest/autorun"
require_relative "boolean_table"

class BooleanTableTest < Minitest::Test
  def test_do_not_override_nil_or_count_an_unanchored_dependency
    g = Chain::Graph.new
    %w[a b c d].each { |id| g.add(id,:return,stop: :outside) }
    g.add("b",:return,literal:"nil")
    g.add("c",:return,source:"d")
    table = Chain::BooleanTable.new([g,g.rows.keys,[],[],[]]).propose(%w[a b c])
    assert_equal Set["bool"],table.values["a"]
    assert_equal Set["nil"],table.values["b"]
    refute table.values.key?("c")
  end
end
