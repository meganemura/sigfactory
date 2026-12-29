# frozen_string_literal: true

require "test_helper"
require_relative "../verification/targets/typing_impact"

class TypingImpactTest < Minitest::Test
  def test_a_changing_denominator_does_not_create_gains
    before = { a: :fixed, b: :fixed, c: :allowed, d: :unknown, e: :blocked, f: :fixed }
    after = { a: :blocked, b: :allowed, c: :fixed, d: :allowed, e: :unknown, f: :fixed }
    report = TypingImpact.compare(before, after, [:b])
    assert_equal({ free: 2, allowed: 1, unknown: 1 }, report[:snapshots][:before])
    assert_equal({ free: 3, allowed: 2, unknown: 1 }, report[:snapshots][:after])
    assert_equal [2, 1, 2], report.values_at(:became_free, :became_fixed, :unknown)
    assert_equal [0, 0, 0], report.values_at(:common_free, :gained, :lost)
    assert_equal 1, report[:forecast][:excluded]
  end

  def test_counts_reversals_and_forecast_errors
    before = { a: :allowed, b: :blocked, c: :blocked, d: :fixed, e: :allowed, f: :unknown, g: :on_gems }
    after = { g: :allowed, f: :allowed, e: :fixed, d: :allowed, c: :blocked, b: :allowed, a: :blocked }
    assert_raises(ArgumentError) { TypingImpact.compare(before, after.except(:a)) }
    assert_raises(ArgumentError) { TypingImpact.compare(before, after, [:b, :b]) }
    assert_raises(ArgumentError) { TypingImpact.compare(before, after, [:x]) }
    refute TypingImpact.compare(before, after).key?(:forecast)
    report = TypingImpact.compare(before, after, [:b, :c, :f])
    assert_equal [1, 2, 4, 1, 2, 2, 1], report.values_at(:unknown, :fixed_either, :common_free, :before, :after, :gained, :lost)
    assert_equal({ predicted: 3, excluded: 1, hits: 1, misses: 1, false_positives: 1 }, report[:forecast])
  end

  def test_reads_private_refs_and_rejects_incomplete_evidence
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/refs")
      method = { target: "::Ticket#title", path: "app/ticket.rb", line: 1 }
      File.write("#{dir}/methods.json", JSON.generate([method]))
      read = -> { TypingImpact.snapshot(dir).fetch("::Ticket#title") }
      assert_equal :unknown, read.call
      write = lambda do |ok, reasons, count|
        rows = [{ method: method, exit: ok ? 0 : 1 }, *reasons,
                { result: { method: method[:target], complete: ok, blockers: ok ? 0 : 1, assumptions: count } }]
        File.write(Renamable.refs_file(dir, 0), rows.map { JSON.generate(_1) }.join("\n"))
      end
      write.call(true, [], 0)
      assert_equal :allowed, read.call
      write.call(true, [], 1)
      assert_equal :unknown, read.call
      write.call(true, [{ assumption: { reason: "#{Renamable::ON_GEMS}an external assumption" } }], 1)
      assert_equal :on_gems, read.call
      write.call(false, [{ blocker: { reason: "declared by a library" } }], 0)
      assert_equal :fixed, read.call
      write.call(false, [{ blocker: { reason: "the receiver is untyped" } }], 0)
      assert_equal :blocked, read.call
    end
  end
end
