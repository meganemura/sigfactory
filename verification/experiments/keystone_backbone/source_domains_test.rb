# frozen_string_literal: true

require "minitest/autorun"
require_relative "source_domains"

class SourceDomainsTest < Minitest::Test
  VALUES = { "nil" => nil, "false" => false, "::Integer" => 1, "::String" => "s" }.freeze

  def tree(expr)
    parsed = Prism.parse("def shop(x) = #{expr}")
    raise unless parsed.success?
    parsed.value.statements.body.first
  end

  def test_predicate
    body = tree("a().nil? ? b() : c()")
    model = SourceDomains.new(body) { |n| n.name == :a ? %w[nil ::String] : ["::Integer"] }
    assert_equal ["::Integer"], model.expansion
    assert_equal %w[::Integer ::String], model.expansion(pool: true)
    assert_equal [:forward, "::Integer"], model.classify
  end

  def test_discarded_predicate_domains
    body = tree("a().nil? ? b() : c()")
    totals = Hash.new(0)
    domains = (1..4).flat_map { |size| VALUES.keys.combination(size).to_a }
    domains.repeated_permutation(3) do |a, b, c|
      table = { a: a, b: b, c: c }
      model = SourceDomains.new(body) { |n| table.fetch(n.name) }
      expected = a.product(b, c).map { |i, j, k| VALUES.fetch(i).nil? ? j : k }.uniq.sort
      assert_equal expected, model.expansion
      model.audit(totals)
    end
    assert_equal [508, 0, 2867, 800, 128, 128], totals.values_at(:forward, :extra, :alternative, :leak, :lost_singleton, :visited_lost)
  end

  def test_all_domains
    body = tree("(x && a()) || (x ? b() : c())")
    domains = (1..4).flat_map { |size| VALUES.keys.combination(size).to_a }
    totals = Hash.new(0)
    domains.repeated_permutation(3) do |a, b, c|
      table = { a: a, b: b, c: c }
      model = SourceDomains.new(body) { |n| table.fetch(n.name) }
      exact = a.product(b, c, [true, false]).map do |i, j, k, x|
        ((x && VALUES.fetch(i)) || (x ? VALUES.fetch(j) : VALUES.fetch(k)))
      end.uniq.map { |value| VALUES.key(value) }.sort
      assert_equal exact, model.expansion
      label, type = model.audit(totals)
      truth = a - ShortCircuit::FALSEY
      expected = truth == a && (truth | c).size == 1 && !(b - c).empty?
      assert_equal expected, label == :extra
      next unless expected
      assert_equal [:extra, type], SourceDomains.new(body) { |n| n.name == :b ? ShortCircuit::DOMAIN : table.fetch(n.name) }.classify
      [:a, :c].each do |name|
        wide = SourceDomains.new(body) { |n| table.fetch(n.name) + (n.name == name ? ["::Fresh"] : []) }
        assert_equal [:alternative], wide.classify
      end
    end
    assert_equal [20, 28, 3327, 112, 16, 0], totals.values_at(:forward, :extra, :alternative, :leak, :lost_singleton, :visited_leak)
  end
end
