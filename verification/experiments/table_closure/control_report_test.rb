# frozen_string_literal: true

require "minitest/autorun"
require_relative "control_report"

class ControlReportTest < Minitest::Test
  def test_configuration
    first, second = ConfigControl.fragment(GammaSplit.hypotheses)
    assert_equal 188, ControlReport.check_pair(first, second)
    assert_raises(RuntimeError) { ControlReport.check_pair(first, second + "# changed\n") }
    assert_raises(RuntimeError) { ControlReport.check_pair(first, second.lines.reverse.join) }
  end

  def test_union
    key = "m:::Shop#title"
    initial = { key => [:typed, "::String"] }
    raw = { "m:::Shop#closed?" => [:untyped, nil] }
    rows = ControlReport.compare(initial, raw, initial, initial)
    assert_equal 2, rows.size
    assert_equal [key], rows.select { _1[:matches_original] }.map { _1[:id] }
    assert rows.all? { _1[:changed_in_pair] }
    assert_equal :absent, rows.first[:shape]
  end
end
