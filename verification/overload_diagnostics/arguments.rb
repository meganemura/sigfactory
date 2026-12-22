# frozen_string_literal: true

# Run from the candidate checkout with each checker as in replay.rb.
# Each concrete receiver rejects all four calls. The alternative
# receiver must not silence them just because it knows the names.
require "test_helper"

class AlternativeArguments < Minitest::Test
  def test_alternative_must_accept_arguments
    inputs = { single: "Order", many: "Array[Order]", ambiguous: "untyped" }
    methods = inputs.keys.map do |name|
      <<~SRC
        def #{name}(ids)
          wanted = #{name == :ambiguous ? "Order.find(ids)" : "ids"}
          wanted.map(&42)
          wanted.each(&"x")
          wanted.each_with_index(&true)
          wanted.fetch("bad") { 3 }
        end
      SRC
    end
    src = "class Probe\n" + methods.join + "end\n"
    signatures = inputs.map { |name, type| "def #{name}: (#{type} ids) -> untyped" }
    sig = "class Probe\n" + signatures.join("\n") + "\nend\n"
    rows = Probe.check(src, rbs: sig)
    lines = rows.map(&:line).uniq.sort
    expected = src.lines.each_with_index.filter_map { |s, i| i + 1 if s.strip.start_with?("wanted.") }
    assert_equal 12, expected.size
    inputs.keys.zip(expected.each_slice(4)).each do |name, group|
      p [name, (group & lines).size, group - lines]
    end
    assert_equal expected, lines
  end
end
