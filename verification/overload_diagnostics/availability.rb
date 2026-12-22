# frozen_string_literal: true

# Run from the candidate checkout with each checker. The first send
# asks about availability. Only the second invokes the missing method.
# This tests alternative-overload filtering, not safety for all IDs.
require "test_helper"

class AvailabilityCheck < Minitest::Test
  def test_only_the_invocation_fails_for_both_receivers
    inputs = { single: "Order", many: "Array[Order]", ambiguous: "untyped" }
    methods = inputs.keys.map do |name|
      <<~SRC
        def #{name}(ids)
          wanted = #{name == :ambiguous ? "Order.find(ids)" : "ids"}
          wanted.each { |one| defined?(one.nmae) }
          wanted.each { |one| one.nmae }
        end
      SRC
    end
    src = "class Probe\n" + methods.join + "end\n"
    signatures = inputs.map { |name, type| "def #{name}: (#{type} ids) -> untyped" }
    sig = "class Probe\n" + signatures.join("\n") + "\nend\n"
    rows = Probe.check(src, rbs: sig)
    lines = rows.map(&:line).uniq.sort
    expected = src.lines.each_with_index.filter_map { |s, i| i + 1 if s.strip.start_with?("wanted.") }
    assert_equal 6, expected.size
    single, many, ambiguous = expected.each_slice(2).to_a
    assert_equal single, lines & single
    assert_equal [many.last], lines & many
    assert_equal [ambiguous.last], lines & ambiguous
  end

  # Independent of overload choice. The array iteration really runs,
  # but the missing method must not be called on the observed Order.
  def test_explicit_array_guards
    src = <<~SRC
      class Probe
        def many(wanted)
          wanted.each { |one| one.nmae if defined?(one.nmae) }
          wanted.each { |one| one.nmae if one.respond_to?(:nmae) }
          wanted.each { |one| next unless defined?(one.nmae); one.nmae }
          wanted.each { |one| defined?(one.nmae) && one.nmae }
          wanted.each { |one| one.nmae }
          wanted.each { |one| one.note }
        end
      end
    SRC
    sig = "class Probe\n  def many: (Array[Order] wanted) -> untyped\nend\n"
    lines = Probe.check(src, rbs: sig).map(&:line).uniq.sort
    assert_equal [7], lines
  end
end
