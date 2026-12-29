# frozen_string_literal: true

require "minitest/autorun"
require_relative "change_findings"

class ChangeFindingsTest < Minitest::Test
  ROW = { "id" => "Ruby::NoMethod", "path" => "test/cart_test.rb", "line" => 4,
          "column" => 3, "message" => "nil cannot receive upcase" }.freeze

  def test_keeps_test_premises_separate_from_diagnostics
    before = ChangeFindings.snapshot([ROW], [{ "assumed" => "contract" }])
    after = ChangeFindings.snapshot([], [ROW, ROW.merge("path" => "app/cart.rb")])
    diff = ChangeFindings.changes(before, after)
    assert_equal [ROW], diff.dig(:test_risks, :added)
    assert_equal [ROW], diff.dig(:diagnostics, :removed)
    assert_empty diff.dig(:diagnostics, :added)
  end

  def test_cancels_only_matching_occurrences
    before = ChangeFindings.snapshot([], [ROW])
    after = ChangeFindings.snapshot([], [ROW, ROW])
    assert_equal [ROW], ChangeFindings.changes(before, after).dig(:test_risks, :added)
  end

  def test_incomplete_reports_do_not_count_as_clean
    assert_raises(RuntimeError) { ChangeFindings.snapshot([{ "id" => "Sigfactory::NotChecked" }], []) }
    assert_raises(KeyError) { ChangeFindings.snapshot([], [ROW.except("message")]) }
  end
end
