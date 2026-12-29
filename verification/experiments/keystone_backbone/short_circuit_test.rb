# frozen_string_literal: true

require "minitest/autorun"
require_relative "short_circuit"

class ShortCircuitTest < Minitest::Test
  def shop(code, domain = ShortCircuit::DOMAIN)
    parsed = Prism.parse("def shop(x, y)\n#{code}\nend")
    raise unless parsed.success?
    ShortCircuit.new(parsed.value.statements.body.first, domain)
  end

  def test_short_values
    assert_equal %w[false nil], shop("x && 1", %w[false nil]).outputs
    assert_equal ["::Integer"], shop("x || 1", %w[false nil]).outputs
    assert_equal [:alternative], shop("x && true").classify
    assert_equal [:forward, "bool"], shop("x && true", %w[true false]).classify
    assert_equal [:alternative], shop("(x && 1) || (y ? 'bad' : 2)").classify
    assert_equal [:alternative], shop("(check() && 1) || (check() ? 'bad' : 2)").classify
    assert_equal [:alternative], shop("(x && false) || (x ? 'bad' : 2)").classify
    assert_equal [:extra, "::Integer"], shop("(x && 1) || (x ? unknown : 2)").classify
  end

  def test_guarded_returns
    assert_equal [:extra, "::Integer"], shop("return 1 if x
x || 2").classify
    assert_equal [:extra, "::Integer"], shop("return 1 unless x
x && 2").classify
    assert_equal [:alternative], shop("return 1 if x
x = y
x || 2").classify
    assert_equal [:alternative], shop("return if x
x || 2").classify
    assert_equal :opaque_return, shop("visit { return 1 }
x || 2").scope
  end

  def test_product
    values = { "false" => false, "nil" => nil, "true" => true, "1" => 1, "'x'" => "x" }
    tally = Hash.new(0)
    values.keys.repeated_permutation(3) do |first, hidden, fallback|
      code = "(x && #{first}) || (x ? #{hidden} : #{fallback})"
      model = shop(code)
      a, b, c = values.values_at(first, hidden, fallback)
      type = ->(v) { [true, false].include?(v) ? "bool" : v.nil? ? "nil" : "::#{v.class}" }
      exact = values.values.map { |x| type.call((x && a) || (x ? b : c)) }.uniq
      local = values.values.product(values.values).map { |x, y| type.call((x && a) || (y ? b : c)) }.uniq
      assert_equal exact.sort, model.types.sort
      assert_equal local.sort, model.types(share: false).sort
      label = model.classify
      tally[label.first] += 1
      expected = !!a && type.call(a) == type.call(c) && type.call(b) != type.call(c)
      assert_equal expected, label.first == :extra
      next unless expected
      assert_equal label, shop(code, ShortCircuit::DOMAIN + ["::Fresh"]).classify
      assert_equal label, shop(code.sub("? #{hidden} :", "? unknown :")).classify
      assert_equal [:alternative], shop(code.sub("(x ?", "(y ?")).classify
    end
    assert_equal({ forward: 20, alternative: 91, extra: 14 }, tally)
  end
end
