# frozen_string_literal: true

require "minitest/autorun"
require_relative "check_change_callers"

class CheckChangeCallersTest < Minitest::Test
  ROOT = File.join(__dir__, "codetriage")

  def trace
    JSON.load_file(File.join(__dir__, "../../docs/research/2026-12/20-callers.json"))
  end

  def replay(data)
    skip "CodeTriage submodule unavailable" unless File.file?(File.join(ROOT, CheckNilAssociation::FILE))
    CheckChangeCallers.verify(ROOT, data)
  end

  def test_complete_matrix
    report = replay(trace)
    assert_equal %w[fetcher comments_fetcher], report.keys
    report.each_value do |row|
      assert_equal [16, 3, 0], row.values_at(:pairs, :reached, :fixed)
      assert_equal [[[false, false, true, false], "name@60", "TypeError@join"]], row[:changed]
    end
  end

  def test_missing_and_duplicate_inputs
    data = trace
    rows = data["after"]["comments_fetcher"]
    rows[2] = rows.first
    assert_raises(RuntimeError) { CheckChangeCallers.certificate(data) }
    rows.pop
    assert_raises(RuntimeError) { CheckChangeCallers.certificate(data) }
  end

  def test_wrong_source_or_edit
    data = trace
    data["files"]["github_fetcher/issue.rb"] = "wrong"
    assert_raises(RuntimeError) { replay(data) }
    data = trace
    data["edit"] = "repo.name"
    assert_raises(RuntimeError) { replay(data) }
  end

  def test_lean_rejects_a_spurious_fix_reordering_or_cache_write
    data = trace
    data["after"]["fetcher"][2]["result"] = "success"
    data["before"]["comments_fetcher"][0]["events"].reverse!
    data["after"]["comments_fetcher"][2]["cached"] = true
    error = assert_raises(RuntimeError) { replay(data) }
    assert_operator error.message.scan(/CallerReplay\.lean:\d+:\d+: error/).size, :>=, 3
  end
end
