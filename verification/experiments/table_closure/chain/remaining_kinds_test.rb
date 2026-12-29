# frozen_string_literal: true

require "minitest/autorun"
require_relative "remaining_kinds"

class RemainingKindsTest < Minitest::Test
  def test_required_only_at_minimum_width
    g = Chain::Graph.new
    g.add("a", :input, stop: :local_binding)
    g.add("b", :input, stop: :local_binding)
    g.add("c", :input, stop: :receiver)
    g.add("d", :input, stop: :complex_call)
    result = Chain::RemainingKinds.summary(Chain::CategoryCut.new([g]), 2)
    assert_equal 1, result[:width]
    assert_equal [:local_binding], result[:required]
    assert_empty result[:always]
    assert_equal 4, result[:fewer_minimum]
  end
end
