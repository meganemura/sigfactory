# frozen_string_literal: true

require "minitest/autorun"
require_relative "missing_anchors"

class MissingAnchorsTest < Minitest::Test
  def test_anchors_and_dependency_losses
    g = Chain::Graph.new
    g.add("r",:return,stop: :outside)
    g.add("u",:return,source:"r")
    g.add("p",:return,source:"u")
    g.add("p",:return,literal:"::String")
    g.add("d",:return,source:"p")
    table = Chain::MissingAnchors.new([g,g.rows.keys,Set.new,Set.new,[]])
    assert_equal({"r"=>:root,"u"=>:unanchored_user,"p"=>:partial,"d"=>:downstream},table.classify)
  end
end
