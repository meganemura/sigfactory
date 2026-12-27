# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require_relative "render"

class RenderTest < Minitest::Test
  def test_grouping_preserves_source_and_input_locations
    row = { path: "sig/shop.rbs", line: 7, type: "String", subject: "name", kind: "rule", at: "cart.rb:9", what: "unknown caller" }
    other = row.merge(subject: "price", kind: "other", at: nil, what: "different result")
    stream = StringIO.new([row, other, row.merge(subject: "title")].map { JSON.generate(_1) + "\n" }.join)
    out = StringIO.new
    diagnostics = StringIO.new
    Render.show(stream, out, diagnostics)
    assert_equal "3 input rows\n", diagnostics.string
    assert_equal 2, out.string.lines.size
    first, second = out.string.lines
    assert_includes first, "sig/shop.rbs:7"
    assert_includes first, "cart.rb:9"
    assert_includes first, "--leaks --json lines 1,3"
    assert_includes second, "--leaks --json lines 2"
  end

  def test_incomplete_input_does_not_print_a_partial_report
    out = StringIO.new
    assert_raises(KeyError) { Render.show(StringIO.new("{}\n"), out) }
    assert_empty out.string
  end
end
