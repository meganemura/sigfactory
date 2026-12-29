# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_path_results"

class GuardPathResultsTest < Minitest::Test
  def test_tags_never_cross_a_conversion
    g = Chain::Graph.new
    g.add("receiver",:return,literal:"::String")
    g.add("result",:return,source:"receiver",requires:[:free_result])
    g.add("copy",:pass,source:"result")
    g.add("branch",:return,source:"copy")
    g.add("branch",:return,literal:"nil")
    g.add("mixed",:return,source:"copy")
    g.add("mixed",:return,literal:"::Integer")
    trace = Chain::ScoreProvenance.new([g,[],Set.new,Set.new],Set.new)
    labels = g.rows.keys.map { |key| Chain::GuardPathResults.classify(trace,key) }
    assert_equal %i[no_conversion no_tag no_tag nil_only alternative],labels
  end
end
