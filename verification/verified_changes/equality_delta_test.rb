# frozen_string_literal: true

require "minitest/autorun"
require_relative "equality_delta"

class EqualityDeltaTest < Minitest::Test
  Diff = VerifiedChanges::EqualityDelta
  SRC = "# frozen_string_literal: true\nclass Sample; TAG = '雪'; def f = label == TAG; end"

  def test_exact_witnesses_against_ruby
    sources = [SRC, SRC.sub("'雪'", "'雨'"), SRC.sub("== TAG", "== '雪'")]
    targets = sources.map { Diff.target(_1, :f, kind: :string) }
    ints = [-1, 0].map { Diff.target(SRC.sub("== TAG", "== #{_1}"), :f, kind: :integer) }
    changed, same, integer = Diff.verify([[targets[0], targets[1]], [targets[0], targets[2]], ints])
    objects = sources.map do |src|
      mod = Module.new
      mod.module_eval(src)
      klass = mod.const_get(:Sample)
      klass.attr_accessor(:label)
      klass.new
    end
    expected = [nil, "雪", "雨", "", "雪 "].filter_map do |x|
      old, new_value, equivalent = objects.map { |obj| obj.label = x; obj.f }
      assert_equal old, equivalent
      { input: x, before: old, after: new_value } if old != new_value
    end
    assert_equal expected, changed
    assert_empty same
    assert_equal [-1, 0], integer.map { _1[:input] }
  end

  def test_invalidated_comparisons
    [SRC.sub("label", "other"), SRC.sub("==", "!="), SRC.sub("true", "false"),
     SRC.sub("== TAG", "== 1"), SRC.sub("TAG =", "TAG = 'x'; TAG =")].each do |edit|
      assert_equal :unknown, Diff.compare(SRC, edit, :f, kind: :string)[:status]
    end
  end
end
