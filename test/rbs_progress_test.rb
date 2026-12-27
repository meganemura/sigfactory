# frozen_string_literal: true

require "test_helper"

class RbsProgressTest < Minitest::Test
  class Clock < Sigfactory::RbsProgress
    attr_writer :time

    def now = @time || 0.0
  end

  def test_estimates_only_the_rounds_from_the_first_three_completed_rounds
    err = StringIO.new
    progress = Clock.new(err, Struct.new(:plain?).new(false))
    progress.watch do
      progress.time = 50.0
      progress.advance(1)
      progress.report
      [52.0, 55.0, 62.0].each_with_index do |at, index|
        progress.time = at
        progress.advance(index + 2)
      end
      progress.time = 65.0
      progress.report
      progress.time = 68.0
      progress.advance(nil)
      0
    end
    lines = err.string.lines
    assert_equal 6, lines.size
    assert_includes lines[0], "round 1, estimated time left in rounds unknown"
    assert_includes lines[1], "round 1 took 2.0s"
    assert_includes lines[2], "round 2 took 3.0s, estimated time left in rounds unknown"
    assert_equal "sigfactory rbs (62s elapsed) inferring types, round 4, round 3 took 7.0s, estimated time left in rounds 44-84s (assuming 14-24 rounds)\n", lines[3]
    assert_includes lines[4], "41-81s"
    assert_equal "sigfactory rbs (68s elapsed) checking signatures, round 4 took 6.0s\n", lines[5]
  end

  def test_a_gem_does_not_use_the_duration_range_of_rails_apps
    err = StringIO.new
    progress = Clock.new(err, Struct.new(:plain?).new(true))
    4.times do |index|
      progress.time = index.to_f
      progress.advance(index + 1)
    end
    assert_includes err.string.lines.last, "estimated time left in rounds unknown"
  end

  def test_past_the_observed_range_the_finish_is_unknown
    err = StringIO.new
    progress = Clock.new(err, Struct.new(:plain?).new(false))
    25.times do |index|
      progress.time = index.to_f
      progress.advance(index + 1)
    end
    assert_includes err.string.lines.last, "round 24 took 1.0s, estimated time left in rounds unknown"
  end

  def test_shop_ignores_only_complete_timer_lines
    err = StringIO.new
    progress = Clock.new(err, Struct.new(:plain?).new(false))
    progress.time = 30.0
    progress.stage = "reporting signatures"
    progress.report
    tick = "sigfactory rbs (30s elapsed) reporting signatures\n"
    assert_equal tick, err.string
    warning = "sigfactory rbs (30s elapsed) reporting signatures failed\n"
    assert_equal warning, Shop.without_rbs_ticks(err.string + warning)
    progress.advance(1)
    progress.report
    assert_equal err.string.delete_prefix(tick), Shop.without_rbs_ticks(err.string)
  end

  def test_a_closed_reader_cannot_interrupt_a_round
    err = StringIO.new
    err.close
    progress = Clock.new(err, Struct.new(:plain?).new(false))
    assert_equal 0, progress.watch {
      progress.advance(1)
      progress.advance(nil)
      0
    }
  end
end
