# frozen_string_literal: true

require "minitest/autorun"
require_relative "declaration_coverage"

class PlaceChangesTest < Minitest::Test
  def test_a_delegate_changes_shape_and_a_result_becomes_void
    inventory = DeclarationCoverage::PlaceChanges.new("a.rb" => "class A; delegate :find, to: :store; end")
    first = ["class A\n  def find: (Integer) -> String\nend"]
    last = ["class A\n  def find: (*untyped, **untyped) -> void\nend"]
    delta = inventory.compare(first, last)
    assert_equal [2, 3, 1, 1, 2, 0], delta.values_at(:before, :after, :removed, :removed_typed, :added, :added_typed)
    assert_equal [0, 0, 1, 1], delta.values_at(:lost, :gained, :changed_spelling, :changed_to_void)
    assert_equal [1, 0], inventory.compare(last, first).values_at(:added_typed, :changed_to_void)
  end

  def test_overload_order_does_not_change_a_place
    inventory = DeclarationCoverage::PlaceChanges.new("a.rb" => "class A; def self.convert(n); n; end; end")
    types = ["(Integer) -> String", "(String) -> Integer"]
    signatures = [types, types.reverse].map { |list| ["class A\n  def self.convert: #{list.join(' | ')}\nend"] }
    assert_equal [2, 0], inventory.compare(*signatures).values_at(:same_spelling, :changed_spelling)
  end

  def test_void_transitions_follow_the_ordinary_counter_across_overloads
    files = { "a.rb" => "class A; def f(x) = x; end" }
    counter = Sigfactory::TypeBreakdown.new(files)
    inventory = DeclarationCoverage::PlaceChanges.new(files)
    rows = ["(Integer) -> String", "(Integer) -> void", "(Integer) -> void | (String) -> untyped",
            "(String) -> untyped | (Integer) -> void", "(Integer) -> void | (String) -> String",
            "(Integer) -> untyped", "(_Needs_label) -> _Needs_label", "(Integer) -> void | (String) -> void"]
    signatures = rows.map { ["class A\n  def f: #{_1}\nend"] }
    signatures.product(signatures).each do |a, b|
      first = counter.measure(a).fetch(:results)
      last = counter.measure(b).fetch(:results)
      present = (first.fetch(:typed) + first.fetch(:interface)).positive?
      expected = present && first.fetch(:void).zero? && last.fetch(:void).positive? ? 1 : 0
      assert_equal expected, inventory.compare(a, b).fetch(:changed_to_void), [a, b].inspect
    end
  end

  def test_a_loss_and_a_gain_can_cancel_in_the_total
    inventory = DeclarationCoverage::PlaceChanges.new("a.rb" => "class A; def save(n); @n = n; end; end")
    first = ["class A\n  @n: Integer\n  def save: (untyped) -> String\nend"]
    last = ["class A\n  @n: untyped\n  def save: (Integer) -> String\nend"]
    assert_equal [1, 1, 1], inventory.compare(first, last).values_at(:lost, :gained, :same_spelling)
    assert_equal [2, 1], inventory.compare(first, first).values_at(:same_spelling, :stayed_untyped)
    assert_raises(ArgumentError) { inventory.compare(first, []) }
    assert_raises(ArgumentError) { inventory.compare(["class"], last) }
  end
end
