# frozen_string_literal: true

require "test_helper"

class InitProgressTest < Minitest::Test
  def test_short_runs_and_failures_leave_no_reporter
    err = StringIO.new
    progress = Sigfactory::InitProgress.new(err, Struct.new(:inference_round).new)
    before = Thread.list
    assert_equal 1, progress.watch { 1 }
    assert_raises(ArgumentError) { progress.watch { raise ArgumentError } }
    assert_empty Thread.list - before
    assert_empty err.string
  end

  def test_a_closed_reader_preserves_the_status_and_the_original_exception
    reader, writer = IO.pipe
    reader.close
    attempts = Queue.new
    workspace = Object.new
    workspace.define_singleton_method(:inference_round) { attempts << true; nil }
    progress = Sigfactory::InitProgress.new(writer, workspace)
    assert_equal 0, progress.watch(interval: 0.01) {
      assert attempts.pop(timeout: 5)
      0
    }
    failure = ArgumentError.new("original failure")
    caught = assert_raises(ArgumentError) do
      progress.watch(interval: 0.01) do
        assert attempts.pop(timeout: 5)
        raise failure
      end
    end
    assert_same failure, caught
  ensure
    writer.close
  end

  def test_reports_even_when_the_stage_does_not_change
    assert_reports(nil, "reading app facts", "reading app facts")
    assert_reports(2, "generating signatures", "generating signatures, round 2")
  end

  def assert_reports(round, stage, expected)
    reader, writer = IO.pipe
    writer.sync = false
    reader.timeout = 5
    workspace = Struct.new(:inference_round).new(round)
    progress = Sigfactory::InitProgress.new(writer, workspace)
    progress.stage = stage
    progress.watch(interval: 0.01) do
      2.times do
        assert_match(/\Asigfactory init \(\d+s elapsed\) #{expected}\n\z/, reader.gets)
      end
      0
    end
  ensure
    writer.close
    reader.close
  end
end
