# frozen_string_literal: true

require "minitest/autorun"
require_relative "read_sites"

class ReadSitesTest < Minitest::Test
  def shop(expr, mode, domain = ShortCircuit::DOMAIN)
    parsed = Prism.parse("def shop(x)\n#{expr}\nend")
    raise unless parsed.success?
    ReadSites.new(parsed.value.statements.body.first, mode, domain)
  end

  def test_identity_and_replacement
    expr = "(x && 1) || (x.itself ? 'bad' : 2)"
    assert_equal [:extra, "::Integer"], shop(expr, :identity).classify
    assert_equal [:extra, "::Integer"], shop(expr, :identity, ShortCircuit::DOMAIN + ["::Fresh"]).classify
    assert_equal [:alternative], shop(expr, :free).classify
    assert_equal [:alternative], shop(expr.sub("itself", "each"), :identity).classify
    assert_equal [:alternative], shop(expr.sub("itself", "nil?"), :predicates).classify
    assert_equal [:extra, "::Integer"], shop(expr.gsub("x.itself", "x.tag").sub("x &&", "x.tag &&"), :stable_call).classify
  end

  def test_receiver_tables
    values = [nil, false, true, 1]
    tally = Hash.new(0)
    values.repeated_permutation(4) do |outputs|
      table = values.zip(outputs).to_h
      possible = lambda do |first, second|
        ((first && 1) || (table.fetch(second) ? "bad" : 2)).class
      end
      local = values.product(values).map { |x, y| possible.call(x, y) }.uniq
      exact = values.map { |x| possible.call(x, x) }
      result = Dispatch.classify(exact, known_receiver: local.size == 1)
      tally[result.first] += 1
      assert_equal !table[nil] && !table[false], exact.uniq == [Integer]
      next unless result.first == :extra
      table[:fresh] = true
      assert_equal [Integer], table.keys.map { |x| possible.call(x, x) }.uniq
      table[nil] = true
      assert_equal [Integer, String], table.keys.map { |x| possible.call(x, x) }.uniq.sort_by(&:name)
    end
    assert_equal({ forward: 16, extra: 48, alternative: 192 }, tally)
  end
end
