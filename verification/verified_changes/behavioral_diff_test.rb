# frozen_string_literal: true

require "minitest/autorun"
require_relative "behavioral_diff"

class BehavioralDiffTest < Minitest::Test
  Diff = VerifiedChanges::BehavioralDiff

  def test_checked_witnesses_against_fixed_ruby_examples
    snapshots = %w[before after].map { File.read(File.join(__dir__, "examples", "#{_1}.rb")) }
    # Only the two fixed test fixtures run in Ruby, never the CLI inputs.
    instances = snapshots.map do |source|
      mod = Module.new
      mod.module_eval(source)
      mod.const_get(:Preference, false).new
    end
    result = Diff.compare(*snapshots)
    assert_equal %i[flag missing publish], result[:review].map { _1[:method] }
    assert_equal %i[changed preserved changed unknown], result[:rows].map { _1[:verdict] }
    result[:rows].first(3).each do |row|
      expected = Diff::DOMAIN.filter_map do |x|
        a, b = instances.map { _1.public_send(row[:method], x) }
        { input: x, before: a, after: b } unless a == b
      end
      assert_equal expected, row[:witnesses]
    end
  end

  def test_unchecked_cases_stay_visible
    result = Diff.compare(<<~OLD, <<~NEW)
      class Sample
        def flag(x) = x
        def maybe(x) = flag(x)
        def deleted(x) = nil
        def recur(x) = recur(x)
      end
    OLD
      class Sample
        def flag(x) = x&.nil?
        def maybe(x) = flag(x)
        def recur(x) = recur(x)
        def added(x) = x
      end
    NEW
    assert_equal [:unknown] * 5, result[:review].map { _1[:verdict] }
    assert_equal :unknown, Diff.compare("class", "class")[:review].first[:verdict]
  end

  def test_false_is_distinct_from_nil_in_short_circuit
    report = Diff.compare("class A; def f(x) = x && true; end", "class A; def f(x) = !!x; end")
    assert_equal [{ input: nil, before: nil, after: false }], report[:review].first[:witnesses]
  end
end
