# frozen_string_literal: true

require "minitest/autorun"
require_relative "open_guard_causes"

class OpenGuardCausesTest < Minitest::Test
  def test_width_cannot_restore_a_missing_input
    graph = Chain::Graph.new
    graph.add("root",:return,stop: :outside)
    graph.add("copy",:pass,source:"root")
    graph.add("empty",:return,literal:"nil")
    graph.add("text",:return,literal:"::String")
    %w[mixed partial].each do |id|
      graph.add(id,:pass,source:"text")
      graph.add(id,:return,literal:"::Integer")
    end
    graph.add("partial",:pass,source:"copy")
    graph.add("downstream",:pass,source:"mixed")
    ids = graph.rows.keys
    result = Chain::OpenGuardCauses.classify([graph,ids,[],[],[]],ids)
    assert_equal({"root"=>:root,"copy"=>:unanchored,"empty"=>:nil_only,
                  "text"=>:retained,"mixed"=>:width,"partial"=>:missing_branch,
                  "downstream"=>:width},result)
  end
end
