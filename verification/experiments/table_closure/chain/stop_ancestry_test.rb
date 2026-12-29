# frozen_string_literal: true

require "minitest/autorun"
require_relative "stop_ancestry"

class StopAncestryTest < Minitest::Test
  def test_trace_through_unscored_field_until_known_boundary
    g = Chain::Graph.new
    g.add("result",:return,source:"field")
    g.add("result",:return,stop: :complex_call)
    g.add("field",:write,stop: :no_visible_write)
    g.add("field",:write,source:"paid")
    g.add("paid",:return,stop: :outside)
    roots = Chain::StopAncestry.roots(g,Set["result","field"])
    assert_equal Set[["result",:complex_call],["field",:no_visible_write]],roots["result"]
  end
end
