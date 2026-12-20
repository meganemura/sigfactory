# frozen_string_literal: true

require "minitest/autorun"
require_relative "check_skip_missing_repo"

class CheckSkipMissingRepoTest < Minitest::Test
  ROOT = File.join(__dir__, "codetriage")

  def setup
    @trace = JSON.load_file(File.join(__dir__, "../../docs/research/2026-12/20-skip.json"))
  end

  def replay
    skip "CodeTriage submodule unavailable" unless File.file?(File.join(ROOT, CheckNilAssociation::FILE))
    CheckSkipMissingRepo.verify(ROOT, @trace)
  end

  def test_complete_replay
    counts = replay
    assert_equal 293, counts.values.sum { _1.fetch(:preserved) }
    assert_equal 91, counts.values.sum { _1.fetch(:deferred) }
  end

  def test_missing_case
    @trace.dig("after", "rows", "valid").delete("000010")
    assert_raises(RuntimeError) { CheckSkipMissingRepo.certificate(@trace) }
  end

  def test_false_delivery
    @trace.dig("after", "rows", "assign", "000010").insert(1, "delivered")
    error = assert_raises(RuntimeError) { replay }
    assert_match(/Lean replay failed.*type mismatch/im, error.message)
  end
end
