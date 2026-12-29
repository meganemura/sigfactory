# frozen_string_literal: true

require "minitest/autorun"
require_relative "predicate_domains"

class PredicateDomainsTest < Minitest::Test
  def shop(expr, domain = ShortCircuit::DOMAIN)
    parsed = Prism.parse("def shop = #{expr}")
    raise unless parsed.success?
    PredicateDomains.new(parsed.value.statements.body.first, :predicates, domain)
  end

  def test_three_required
    expr = "(a().nil? && !(b() && nil).nil? && c()) ? 1 : :ok"
    model = shop(expr)
    assert_equal ["::Symbol"], model.pair_union(nil)
    assert_equal %w[::Integer ::Symbol], model.tagged
    assert_equal model.types.sort, model.representatives
    domain = ShortCircuit::DOMAIN
    hits = domain.repeated_permutation(3).select do |a, b, c|
      a == "nil" && b == "false" && !ShortCircuit::FALSEY.include?(c)
    end
    assert_equal 5, hits.size
    domain.combination(3) do |subset|
      expected = hits.any? { |row| (row - subset).empty? }
      assert_equal expected, model.restricted(nil, subset).include?("::Integer")
    end
    assert hits.all? { |row| row.uniq.size == 3 }
    assert_equal model.tagged, shop(expr, domain + ["::Fresh"]).tagged
  end

  def test_literal_and_forwarded_values
    assert_equal ["::String"], shop("a() ? 'paid' : 'free'").tagged
    assert_equal %w[::Integer ::Other ::String ::Symbol bool], shop("a() || 1").tagged
    assert_equal %w[bool nil], shop("a() && true").tagged
  end

  def test_all_observation_triples
    checks = {
      "%s.nil?" => ->(v) { v.nil? },
      "!(%s && nil).nil?" => ->(v) { v == false },
      "%s" => ->(v) { !!v }
    }
    values = [nil, false, true, 1, "text", :ok, Object.new]
    checks.keys.repeated_permutation(3) do |forms|
      clauses = forms.zip(%w[a() b() c()]).map { |form, call| form % call }
      model = shop("(#{clauses.join(' && ')}) ? 1 : :ok")
      outcomes = values.repeated_permutation(3).group_by do |tuple|
        forms.zip(tuple).all? { |form, value| checks.fetch(form).call(value) } ? "::Integer" : "::Symbol"
      end
      assert_equal outcomes.keys.sort, model.tagged
      assert_equal outcomes.keys.sort, model.types.sort
      (1..3).each do |width|
        expected = outcomes.select { |_, rows| rows.any? { _1.uniq.size <= width } }.keys
        assert_equal expected.sort, model.union_for(ShortCircuit::DOMAIN.combination(width))
      end
    end
  end
end
