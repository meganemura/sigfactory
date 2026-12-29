# frozen_string_literal: true

require "minitest/autorun"
require_relative "score_provenance"

class ScoreProvenanceTest < Minitest::Test
  def test_receiver_and_gate_values_are_not_result_types
    g = Chain::Graph.new
    g.add("x",:pass,literal:"::String")
    g.add("y",:return,source:"x",requires:[:free_result])
    g.add("y",:gate,source:"check")
    trace = Chain::ScoreProvenance.new([g,[],Set.new,Set["check"]],Set["check"])
    assert_equal [Set[:conversion,:review,:premise],Set.new],trace.trace("y")
    assert_equal [Set.new,Set["::String"]],trace.trace("x")
  end
end
