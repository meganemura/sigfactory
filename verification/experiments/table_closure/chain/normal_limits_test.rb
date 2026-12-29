# frozen_string_literal: true

require "minitest/autorun"
require_relative "normal_limits"
require_relative "eager_limits"

class NormalLimitsTest < Minitest::Test
  def profile(body)
    scan = Chain::NormalLimits.new
    scan.scan(Prism.parse("class Shop; def sell(x); #{body}; end; end").value)
    scan.profiles["p:::Shop#sell(x)"]
  end

  def test_top_level_send_and_predicate
    assert_equal [false,%w[price sale?]], profile("v = x.price; discount if x.sale?")
    assert_equal [true,["is_a?"]], profile("x.is_a?(Integer)")
  end

  def test_skipped_send_is_not_required
    assert_equal [false,[]], profile("x&.price")
    assert_equal [false,[]], profile("x.price if flag")
    assert_equal [false,[]], profile("return 1 if flag; x.price")
    assert_equal [false,[]], profile("begin; x.price; rescue; 1; end")
    assert_nil profile("x = fallback; x.price")
  end

  def test_nested_and_shadowed
    assert_nil profile("items.each { |x| x.price }")
    assert_equal [false,[]], profile("items.each { x.price }")
  end

  def test_eager_call_arguments
    body = Prism.parse("save(x.price, cost: x.cost); ok && x.skip; obj&.sell(x.later)").value.statements
    calls = Chain::EagerLimits.required(body)
    assert_equal %i[price cost], calls.select { _1.receiver&.slice == "x" }.map(&:name)
    assert_empty Chain::EagerLimits.required(Prism.parse("x.price rescue nil").value.statements)
  end
end
