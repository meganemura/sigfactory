# frozen_string_literal: true

require "minitest/autorun"
require_relative "call_tables"

class CallTablesTest < Minitest::Test
  def shop(expr)
    parsed = Prism.parse("def shop(x)\n#{expr}\nend")
    raise unless parsed.success?
    model = CallTables.new(parsed.value.statements.body.first, :stress, %w[nil false true])
    model.classify
    [model, model.calls.keys.fetch(0)]
  end

  def test_all_nonempty_rows
    model, site = shop("(x && true) || (x.tag ? nil : false)")
    reason, solutions = model.candidates(site)
    assert_equal :possible, reason
    assert_equal ["bool"], solutions.keys
    label, safe = solutions.fetch("bool")
    assert_equal :extra, label
    domain = %w[nil false true]
    subsets = (1..3).flat_map { |n| domain.combination(n).to_a }
    tally = Hash.new(0)
    subsets.repeated_permutation(3) do |rows|
      table = domain.zip(rows).to_h
      results = domain.flat_map do |x|
        table.fetch(x).map { |y| x == "true" || y != "true" ? "bool" : "nil" }
      end.uniq
      assert_equal results.sort, model.project(site, table).sort
      included = table.all? { |x, ys| (ys - safe.fetch(x)).empty? }
      assert_equal results == ["bool"], included
      local = model.project(site, table, share: false)
      tally[Dispatch.classify(results, known_receiver: local.size == 1).first] += 1
    end
    assert_equal({ forward: 27, extra: 36, alternative: 280 }, tally)
  end

  def test_obstructions
    model = CallTables.new(Prism.parse("def shop(x) = x || x.tag").value.statements.body.first)
    model.classify
    assert_equal :bypass, model.candidates(model.calls.keys.first).first
    model, site = shop("x.tag ? x : x")
    assert_equal :row_conflict, model.candidates(site).first
  end
end
