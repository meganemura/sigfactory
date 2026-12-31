# frozen_string_literal: true

require "minitest/autorun"
require "sigfactory/baseline"

class BaselineCountsTest < Minitest::Test
  def finding(line, column)
    Sigfactory::Diagnostic.new(path: "app/cart.rb", line: line, column: column,
                              severity: "error", id: "Ruby::NoMethod",
                              message: "Type `::Integer` does not have method `missing`",
                              model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
  end

  def test_two_histories_one_serialization
    twice = [finding(2, 20), finding(2, 20)]
    separate = [finding(3, 4), finding(4, 4)]
    current = [finding(5, 4), finding(5, 15)]
    saved = Sigfactory::Baseline.of(twice).to_json
    assert_equal saved, Sigfactory::Baseline.of(separate).to_json
    assert_empty Sigfactory::Baseline.parse(saved).apply(current).printed
    assert_equal current.drop(1), Sigfactory::Baseline.of(twice.uniq).apply(current).printed
    assert_empty Sigfactory::Baseline.of(separate.uniq).apply(current).printed
  end

  def test_visible_counts_for_one_key
    (0..8).each do |sites|
      original = Array.new(sites) { |i| finding(i + 1, 4) }
      (0..sites).each do |extra|
        rows = original + original.take(extra).map(&:dup)
        saved = Sigfactory::Baseline.parse(Sigfactory::Baseline.of(rows).to_json)
        distinct = Sigfactory::Baseline.of(rows.uniq)
        (0..18).each do |count|
          current = Array.new(count) { |i| finding(20, i * 12) }
          assert_equal current.drop(sites + extra), saved.apply(current).printed
          assert_equal current.drop(sites), distinct.apply(current).printed
        end
      end
    end
  end
end
