# frozen_string_literal: true

require "minitest/autorun"
require_relative "guards"

class GuardsTest < Minitest::Test
  def shop(code)
    result = Prism.parse("def shop(flag, other)\n#{code}\nend")
    assert result.success?
    Guards.new(result.value.statements.body.first)
  end

  def test_stability
    stable = shop("return true if flag\nflag ? 1 : false")
    assert stable.repeats?
    assert_equal [:extra, "bool"], stable.classify
    assert_equal [:extra, "bool"], shop("return true if flag\nflag ? unknown : false").classify
    assert_equal [:extra, "bool"], shop("return true unless flag\nflag ? false : 1").classify
    assert_equal [:alternative], shop("return true if flag\nflag = other\nflag ? 1 : false").classify
    assert_equal [:alternative], shop("return true if check()\ncheck() ? 1 : false").classify
    assert_equal [:alternative], shop("return true if flag\nflag ? 1 : unknown").classify
    assert_equal [:alternative], shop("return true if flag\nitems.each { flag = other }\nflag ? 1 : false").classify
  end

  # Table 1 maps guard to a fallback type. Table 2 selects between
  # the early type and that fallback. Both tables mention the same guard.
  def check(early, dead, late)
    tags = %w[bool ::Integer ::String nil ::Other]
    inner = [[true, dead], [false, late]]
    outer = [true, false].product(tags).map { |g, t| [g, t, g ? early : t] }
    domains = [[true, false], tags, tags]
    loop do
      before = domains.map(&:size)
      [inner, outer].each do |rows|
        live = rows.select { |row| row.each_index.all? { |i| domains[i].include?(row[i]) } }
        rows.first.each_index { |i| domains[i] &= live.map { |row| row[i] } }
      end
      break if before == domains.map(&:size)
    end
    models = [true, false].product(tags, tags).select { |g, t, r| inner.include?([g, t]) && outer.include?([g, t, r]) }
    assert_equal 2, models.size
    assert_equal [early, late].uniq.sort, models.map(&:last).uniq.sort
    assert_equal [early, late, dead].uniq.sort, domains.last.sort
    answer = Dispatch.classify(models.map(&:last), known_receiver: domains.last.one?)
    assert_equal early == late && dead != early, answer.first == :extra
    if answer.first == :extra
      expanded = inner + [[true, "::Fresh"]]
      larger = outer + [[true, "::Fresh", early], [false, "::Fresh", "::Fresh"]]
      joined = larger.select { |g, t, _| expanded.include?([g, t]) }
      assert_equal [early], joined.map(&:last).uniq
      assert_equal 3, joined.size
      assert_equal [:alternative], Dispatch.classify(joined.map(&:last) + ["::Fresh"])
      assert_includes outer, [false, dead, dead]
    end
    answer.first
  end

  def test_all_triples
    labels = %w[bool ::Integer ::String nil ::Other]
    counts = labels.repeated_permutation(3).map { |a, b, c| check(a, b, c) }.tally
    assert_equal({ forward: 5, extra: 20, alternative: 100 }, counts)
  end
end
