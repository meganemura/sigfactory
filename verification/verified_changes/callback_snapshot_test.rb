# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_snapshot"

class CallbackSnapshotTest < Minitest::Test
  Probe = VerifiedChanges::CallbackSnapshot
  FX = { a: :clear, b: :set }.freeze

  def setup
    @host = Class.new do
      def a; end
      def b; end
    end
    @a, @b = %i[a b].map { Probe::Entry.new(_1, @host.instance_method(_1), [], []) }
  end

  def snapshot(*entries)
    Probe::Snapshot.new(@host, entries)
  end

  def test_order_is_observable
    left = snapshot(@a, @b)
    right = snapshot(@b, @a)
    assert_equal :initialized, Probe.check(left, left, :show, FX)
    assert_equal :unproven, Probe.check(right, right, :show, FX)
    assert_equal :invalidated, Probe.check(left, right, :show, FX)
  end

  def test_changed_inactive_filter_and_missing_summary
    left = snapshot(@b.with(positive: [[:only, ["index"]]]))
    right = snapshot(@b.with(positive: [[:only, ["edit"]]]))
    assert_equal :invalidated, Probe.check(left, right, :show, FX)
    assert_raises(Probe::Unknown) { Probe.check(left, left, :show, {}) }
    assert_raises(Probe::Unknown) { Probe.check(left, left.with(controller: Class.new), :show, FX) }
  end
end
