# frozen_string_literal: true

require "minitest/autorun"
require_relative "bypass"

class BypassTest < Minitest::Test
  def shop(expr)
    tree = Prism.parse("def shop(x, y) = x ? target() : (#{expr})")
    raise unless tree.success?
    model = Bypass.new(tree.value.statements.body.first, :free)
    model.classify
    [model, model.calls.keys.find { _1.name == :target } || raise]
  end

  def test_distinct_reasons
    { "y" => :within, "a()" => :across,
      "a() ? (b() ? 1 : 'bad') : 2" => :fixed }.each do |expr, expected|
      model, site = shop(expr)
      assert_equal expected, model.profile(site).first
      assert_equal model.project(site, {}).sort, model.pair_union(site).sort
    end
  end

  def test_grouping
    tree = Prism.parse("def shop = a() ? (b() ? 1 : nil) : 2")
    plain = Bypass.new(tree.value.statements.body.first, :free)
    assert_equal ["::Integer"], plain.split_outputs(:type.to_proc)
    assert_equal ["::Integer", "nil"], plain.split_outputs(:slice.to_proc).sort
  end

  def test_cartesian
    labels = ShortCircuit::DOMAIN
    model, site = shop("a() ? (b() || c()) : d()")
    labels.combination(2) do |pair|
      expected = pair.repeated_permutation(4).map do |a, b, c, d|
        value = if %w[false nil].include?(a)
                  d
                else
                  %w[false nil].include?(b) ? c : b
                end
        %w[true false].include?(value) ? "bool" : value
      end
      assert_equal expected.uniq.sort, model.restricted(site, pair).sort
    end
  end
end
