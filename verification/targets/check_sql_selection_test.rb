# frozen_string_literal: true

require "minitest/autorun"
require_relative "check_sql_selection"

class CheckSqlSelectionTest < Minitest::Test
  ROOT = File.join(__dir__, "codetriage")

  def setup
    @data = JSON.load_file(File.join(__dir__, "../../docs/research/2026-12/20-sql.json"))
  end

  def replay
    skip "CodeTriage unavailable" unless File.file?(File.join(ROOT, "app/models/issue_assigner.rb"))
    CheckSqlSelection.verify(ROOT, @data)
  end

  def test_recorded_pages
    assert_equal 148, replay
  end

  def test_incomplete_grid
    @data.fetch("rows").pop
    assert_raises(RuntimeError) { CheckSqlSelection.certificate(@data) }
  end

  def test_duplicate_and_underfill
    rows = @data.fetch("rows")
    rows.fetch(2)[5] = [1, 1]
    rows.fetch(3)[5] = []
    error = assert_raises(RuntimeError) { replay }
    assert_match(/SQL replay failed.*decide/im, error.message)
  end
end
