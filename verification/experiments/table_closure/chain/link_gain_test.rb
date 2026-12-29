# frozen_string_literal: true

require "minitest/autorun"
require_relative "link_gain"

class LinkGainTest < Minitest::Test
  def test_distinguish_grant_from_dependency
    g = Chain::Graph.new
    g.add("m", :result, stop: :complex_call)
    g.add("p", :input, stop: :no_visible_call)
    g.add("v", :store, stop: :complex_call)
    g.add("v", :store, stop: :receiver)
    options = { "m" => [{ "p" => Set[:receiver] }], "v" => [{}, {}], "p" => [{}] }
    rows = Chain::LinkGain.classify([[g, options]])
    assert_equal({ "v" => 1 }, rows.fetch(:multiple))
    trial = Chain::Minimum.new(Chain::LinkGain.trial(g, options, :complex_call, false))
    assert_empty trial.close([])
    assert_equal Set["m", "p"], trial.close(["p"])
    grant = Chain::Minimum.new(Chain::LinkGain.trial(g, options, :complex_call, true))
    assert_equal Set["m"], grant.close([])
    assert_equal 2, g.rows["v"].size
    assert_equal :complex_call, g.rows["m"].first.stop
  end
end
