# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_limits"
require_relative "memo_sources"

class MemoLimitsTest < Minitest::Test
  def groups(body)
    scan = Chain::MemoLimits.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse("class Shop; #{body}; end").value)
    scan.build
    scan.classify(scan.graph)
  end

  def test_same_write_produces_two_targets
    rows = groups("def sell; @price ||= fetch; end")
    assert_equal 2, rows.size
    assert_equal [{ "v:::Shop@price" => :call_node }], rows.values.uniq
    assert_empty groups("def sell; @price ||= fetch; end; def reset; @price = 1; end")
  end

  def test_both_source_and_review_are_required
    g = Chain::Graph.new
    g.add("v", :write, stop: :complex_store)
    g.add("m", :return, stop: :memoization)
    g.add("s", :contract, stop: :outside)
    data = [[g, %w[m v], Set["s"], Set.new, [], {}]]
    plans = { "v" => { "v" => "s" }, "m" => { "v" => "s" } }
    copy, _, _, fees = Chain::MemoSources.connect(data, [[g,plans]]).first
    model = Chain::Minimum.new(copy)
    assert_equal 1, fees.size
    assert_equal fees, model.close(fees)
    assert_equal Set["s"], model.close(["s"])
    assert_equal Set["m","v"], model.close(fees | ["s"]) - fees - ["s"]
  end
end
