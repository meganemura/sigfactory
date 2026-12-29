# frozen_string_literal: true

require "minitest/autorun"
require_relative "root_limits"

class RootLimitsTest < Minitest::Test
  def test_root_survives_removal_of_review
    g = Chain::Graph.new
    g.add("m", :read, source: "p")
    g.add("m", :gate, source: "fee")
    g.add("p", :input, stop: :outside)
    g.add("fee", :review, stop: :outside)
    data = [[g,%w[m p],Set.new,Set["fee"],[],{}]]
    rows = [{ "m" => [:parameter,["fee"]] }]
    copy, _, _, fees = Chain::RootLimits.relax(data,rows,:parameter).first
    assert_empty fees
    model = Chain::Minimum.new(copy)
    assert_empty model.close([])
    assert_equal Set["p","m"], model.close(["p"])
    assert_equal 2, g.rows.fetch("m").size
  end
end
