# frozen_string_literal: true

require "minitest/autorun"
require_relative "actual_reviews"

class ActualReviewsTest < Minitest::Test
  def plans(body)
    scan = Chain::ActualReviews.new
    scan.scan(Prism.parse("class Shop; def buy(x); end; def sell(x); end; def run(x); #{body}; end; end").value)
    ids = scan.defs.keys.map { scan.parameter_id(_1,:x) }.to_set
    scan.plans(ids,true)
  end

  def test_two_calls_need_two_checks
    assert_equal 2, plans("buy(x); sell(x)").values.reduce(:|).size
    assert_empty plans("buy(x); x = nil; sell(x)")
    assert_empty plans("buy(x); other.sell(x)")
    assert_empty plans("buy(x); each { sell(x) }")
  end

  def test_paid_screen_retains_existing_check
    graph = Chain::Graph.new
    graph.add("slot",:gate,source: "old")
    graph.add("slot",:unknown,stop: :outside)
    data = [[graph,["slot"],Set.new,Set["old"],[],{}]]
    copy = Chain::ActualReviews.review(data,[{ "slot" => Set["new"] }]).first.first
    assert_equal %w[old new], copy.rows.fetch("slot").map(&:source)
    assert_equal :outside, graph.rows.fetch("slot").last.stop
  end
end
