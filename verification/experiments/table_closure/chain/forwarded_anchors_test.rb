# frozen_string_literal: true

require "minitest/autorun"
require_relative "forwarded_anchors"

class ForwardedAnchorsTest < Minitest::Test
  def test_block_original_input_through_cycle
    g = Chain::Graph.new
    g.add("input",:value,literal:"::Integer")
    g.add("dest",:value,source:"input")
    g.add("dest",:value,source:"other")
    g.add("other",:value,source:"dest")
    check = -> { Chain::ForwardedAnchors.new([g,g.rows.keys,nil,nil,[]]).evidence("input",["dest"]) }
    assert_equal :empty,check.call
    g.add("other",:value,literal:"nil")
    assert_equal :nil_only,check.call
    g.add("other",:value,literal:"::String")
    assert_equal :non_nil,check.call
  end
end
