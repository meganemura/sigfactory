# frozen_string_literal: true

require "minitest/autorun"
require_relative "shared_actuals"

class SharedActualsTest < Minitest::Test
  def buckets(body)
    scan = Chain::SharedActuals.new
    scan.scan(Prism.parse("class Shop; def buy(x); end; def sell(item:); end; def run(x); #{body}; end; end").value)
    scan.buckets(scan.defs.keys.map { |k| scan.parameter_id(k,k.last == "sell" ? :item : :x) }.to_set)
  end

  def test_distinct_calls_and_slots
    assert_equal [:local], buckets("buy(x); sell(item: x)").map(&:first)
    assert_equal [:field], buckets("buy(@x); sell(item: @x)").map(&:first)
    assert_equal [:send], buckets("buy(price); sell(item: price)").map(&:first)
    assert_empty buckets("buy(x); buy(x)")
    assert_empty buckets("buy(x); sell(item: @x)")
    assert_empty buckets("buy(x); sell(other: x)")
  end
end
