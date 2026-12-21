# frozen_string_literal: true

require_relative "test_helper"

class StatsTest < Minitest::Test
  def test_type_coverage_distinguishes_typed_partial_and_untyped_skeletons
    ruby = {
      "app/models/order.rb" => <<~RUBY
        class Order
          def total = 100
          def label(prefix) = prefix.to_s
          def note(text) = text
          def self.recent = []
        end
      RUBY
    }
    rbs = [
      <<~RBS
        class Order
          def total: () -> ::Integer
          def label: (untyped) -> ::String
          def note: (::String) -> untyped
          def self.recent: () -> untyped
        end
      RBS
    ]

    cov = Sigfactory::Stats.type_coverage(ruby, rbs)
    assert_equal 2, cov.typed
    assert_equal 4, cov.total
    assert_in_delta 50.0, cov.percentage
    assert_nil cov.reason
    assert_equal 1, cov.files
  end

  def test_type_coverage_measured_zero_vs_empty
    zero = Sigfactory::Stats.type_coverage(
      { "app/models/a.rb" => "class A\n  def foo = 1\nend\n" },
      ["class A\n  def foo: () -> untyped\nend\n"]
    )
    assert_equal 0, zero.typed
    assert_equal 1, zero.total
    assert_in_delta 0.0, zero.percentage
    assert_nil zero.reason

    empty = Sigfactory::Stats.type_coverage({ "app/models/empty.rb" => "class Empty\nend\n" }, [])
    assert_equal 0, empty.typed
    assert_equal 0, empty.total
    assert_nil empty.percentage
    assert_equal "no application methods in checked files", empty.reason
  end

  def test_call_coverage_sums_across_uneven_files_never_averages
    call_files = [
      {
        "path" => "app/models/tiny.rb",
        "kind" => "ruby",
        "status" => "typed",
        "calls" => [{ "kind" => "typed" }]
      },
      {
        "path" => "app/models/huge.rb",
        "kind" => "ruby",
        "status" => "typed",
        "calls" => [{ "kind" => "typed" }] + Array.new(98) { { "kind" => "untyped" } }
      }
    ]

    cov = Sigfactory::Stats.call_coverage(call_files)
    assert_equal 2, cov.typed
    assert_equal 98, cov.untyped
    assert_equal 0, cov.error
    assert_equal 100, cov.total
    assert_in_delta 2.0, cov.percentage
    refute cov.incomplete
    assert_nil cov.reason
  end

  def test_call_coverage_flags_incomplete_runs_and_empty_vs_zero
    partial = Sigfactory::Stats.call_coverage([
      { "path" => "app/a.rb", "kind" => "ruby", "status" => "typed", "calls" => [{ "kind" => "typed" }, { "kind" => "error" }] },
      { "path" => "app/b.rb", "kind" => "ruby", "status" => "error", "calls" => [] }
    ])
    assert partial.incomplete
    assert_equal 1, partial.unread
    assert_equal 2, partial.total
    assert_in_delta 50.0, partial.percentage
    assert_includes partial.reason, "incomplete run"

    zero = Sigfactory::Stats.call_coverage([
      { "path" => "app/a.rb", "kind" => "ruby", "status" => "typed", "calls" => [{ "kind" => "untyped" }] }
    ])
    assert_equal 0, zero.typed
    assert_equal 1, zero.total
    assert_in_delta 0.0, zero.percentage
    assert_nil zero.reason

    empty = Sigfactory::Stats.call_coverage([
      { "path" => "app/a.rb", "kind" => "ruby", "status" => "typed", "calls" => [] }
    ])
    assert_equal 0, empty.total
    assert_nil empty.percentage
    assert_equal "no method calls in checked files", empty.reason
  end

  def test_call_coverage_keeps_partial_calls_and_counts_each_interrupted_file_once
    file = { "status" => "typed", "calls" => [{ "kind" => "typed" }, { "kind" => "error" }] }
    ordinary = file.merge("diagnostics" => [{ "code" => "Ruby::NoMethod" }])
    refute Sigfactory::Stats.call_coverage([ordinary]).incomplete

    stopped = file.merge("diagnostics" => [{ "code" => "Ruby::UnexpectedError" }] * 2)
    partial = Sigfactory::Stats.call_coverage([stopped, ordinary, { "status" => "unread" }])
    assert partial.incomplete
    assert_equal 1, partial.unread
    assert_equal [2, 2, 4, 50.0], [partial.typed, partial.error, partial.total, partial.percentage]
    assert_includes partial.reason, "1 unread, 1 partially checked"

    empty = Sigfactory::Stats.call_coverage([stopped.merge("calls" => [])])
    assert_nil empty.percentage
    assert empty.incomplete
    assert_includes empty.reason, "Steep stopped"
  end

  def test_verified_coverage_missing_valid_zero_empty_and_stale
    Dir.mktmpdir do |dir|
      missing = Sigfactory::Stats.verified_coverage(File.join(dir, "missing.json"), app_name: "shop")
      assert_nil missing.percentage
      assert_nil missing.verified
      assert_nil missing.total
      assert_includes missing.reason, "no verification evidence"

      path = File.join(dir, "verified-methods.json")
      write_evidence(path, app: "shop", app_revision: "abcdef123456", revision: "111122223333", verified: 417, generated: 11_320)
      valid = Sigfactory::Stats.verified_coverage(path, app_name: "shop", app_revision: "abcdef123456", sigfactory_revision: "111122223333")
      assert_equal 417, valid.verified
      assert_equal 11_320, valid.total
      assert_in_delta 3.68, valid.percentage
      assert_nil valid.reason

      stale_app = Sigfactory::Stats.verified_coverage(path, app_name: "other", app_revision: "abcdef123456")
      assert_nil stale_app.percentage
      assert_includes stale_app.reason, "not other"

      stale_rev = Sigfactory::Stats.verified_coverage(path, app_name: "shop", app_revision: "999999999999")
      assert_nil stale_rev.percentage
      assert_includes stale_rev.reason, "stale"

      stale_sf = Sigfactory::Stats.verified_coverage(path, app_name: "shop", app_revision: "abcdef123456", sigfactory_revision: "444455556666")
      assert_nil stale_sf.percentage
      assert_includes stale_sf.reason, "stale"

      write_evidence(path, app: "shop", app_revision: "abcdef123456", revision: "111122223333", verified: 0, generated: 10)
      zero = Sigfactory::Stats.verified_coverage(path, app_name: "shop", app_revision: "abcdef123456")
      assert_equal 0, zero.verified
      assert_equal 10, zero.total
      assert_in_delta 0.0, zero.percentage
      assert_nil zero.reason

      write_evidence(path, app: "shop", app_revision: "abcdef123456", revision: "111122223333", verified: 0, generated: 0)
      empty = Sigfactory::Stats.verified_coverage(path, app_name: "shop", app_revision: "abcdef123456")
      assert_equal 0, empty.total
      assert_nil empty.percentage
      assert_includes empty.reason, "no generated methods"

      File.write(path, JSON.generate({ "format" => 1, "app" => "shop", "measured" => false, "failure" => "timeout" }))
      failed = Sigfactory::Stats.verified_coverage(path, app_name: "shop")
      assert_nil failed.percentage
      assert_includes failed.reason, "timeout"
    end
  end

  def test_format_text_and_json_output
    report = Sigfactory::Stats::Report.new(
      type_coverage: Sigfactory::Stats::TypeCoverage.new(
        typed: 5, total: 10, percentage: 50.0, reason: nil, files: 3, note: Sigfactory::Stats::TYPE_NOTE
      ),
      call_coverage: Sigfactory::Stats::CallCoverage.new(
        typed: 80, untyped: 15, error: 5, total: 100, percentage: 80.0, reason: nil, files: 3, unread: 0, incomplete: false
      ),
      verified_coverage: Sigfactory::Stats::VerifiedCoverage.new(
        verified: nil, total: nil, percentage: nil, reason: "no verification evidence at .sigfactory/verified-methods.json",
        evidence_path: ".sigfactory/verified-methods.json", app: nil, app_revision: nil, revision: nil
      ),
      scope: []
    )

    text = Sigfactory::Stats.format_text(report)
    assert_includes text, "Type coverage: 50.00% (5/10 methods)"
    assert_includes text, "Call coverage: 80.00% (80/100 calls)"
    assert_includes text, "Verified coverage: N/A (no verification evidence at .sigfactory/verified-methods.json)"

    hash = Sigfactory::Stats.to_h(report)
    assert_in_delta 50.0, hash.dig("type_coverage", "percentage")
    assert_in_delta 80.0, hash.dig("call_coverage", "percentage")
    assert_nil hash.dig("verified_coverage", "percentage")
    assert_equal "no verification evidence at .sigfactory/verified-methods.json", hash.dig("verified_coverage", "reason")

    interrupted = Sigfactory::Stats.call_coverage([
      { "status" => "typed", "calls" => [{ "kind" => "typed" }], "diagnostics" => [{ "code" => "Ruby::UnexpectedError" }] }
    ])
    partial = report.with(call_coverage: interrupted)
    assert_includes Sigfactory::Stats.format_text(partial), "1/1 calls) [incomplete run: 0 unread, 1 partially checked"
    calls = Sigfactory::Stats.to_h(partial).fetch("call_coverage")
    assert calls.fetch("incomplete")
    assert_equal 0, calls.fetch("unread")
    assert_includes calls.fetch("reason"), "Steep stopped"
  end

  private

  def write_evidence(path, app:, app_revision:, revision:, verified:, generated:)
    File.write(path, JSON.generate({
      "format" => 1,
      "app" => app,
      "app_revision" => app_revision,
      "revision" => revision,
      "measured" => true,
      "failure" => nil,
      "totals" => { "verified" => verified, "generated" => generated }
    }))
  end
end
