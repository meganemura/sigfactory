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

  def test_a_call_on_a_value_known_by_its_needs_is_counted_apart
    calls = [
      { "kind" => "typed", "receiver_type" => "::Order" },
      { "kind" => "typed", "receiver_type" => "::Ships::_Needs_label" },
      { "kind" => "typed", "receiver_type" => "::_NeedsReview" },
      { "kind" => "untyped", "receiver_type" => "untyped" }
    ]
    cov = Sigfactory::Stats.call_coverage([{ "path" => "app/a.rb", "status" => "typed", "calls" => calls }])

    assert_equal [2, 1, 1, 4], [cov.typed, cov.interface, cov.untyped, cov.total]
    assert_in_delta 50.0, cov.percentage
  end

  def test_a_result_known_by_its_needs_has_no_type
    rbs = "class A\n  interface _Needs_label\n    def label: (?) -> untyped\n  end\n  def x: () -> _Needs_label\n  def y: () -> ::Integer\nend\n"
    cov = Sigfactory::Stats.type_coverage({ "a.rb" => "class A\n  def x = 1\n  def y = 1\nend\n" }, [rbs])

    assert_equal [1, 2], [cov.typed, cov.total]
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
        interface: 0,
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
  end

  # Evidence that cannot be true, or that does not say for sure what it was
  # measured on, gives no number.
  def test_verified_coverage_refuses_evidence_it_cannot_place
    Dir.mktmpdir do |dir|
      path = File.join(dir, "verified-methods.json")
      right = { app: "shop", app_revision: "abcdef123456", revision: "111122223333", verified: 1, generated: 2 }
      read = lambda do |head: "abcdef123456", at: "", failure: nil, **changes|
        write_evidence(path, **right, **changes)
        File.write(path, JSON.generate(JSON.parse(File.read(path)).merge("failure" => failure)))
        Sigfactory::Stats.verified_coverage(path, app_name: "shop", app_revision: head, app_root: at, sigfactory_revision: "111122223333")
      end
      measured = read.call
      assert_equal 50.0, measured.percentage
      report = Sigfactory::Stats::Report.new(type_coverage: Sigfactory::Stats.type_coverage({}, []), call_coverage: Sigfactory::Stats.call_coverage([]), verified_coverage: measured, scope: [])
      assert_includes Sigfactory::Stats.format_text(report), "Verified coverage: 50.00% (1/2 generated methods)\n  measured at app commit abcdef12; edits since then are not in it\n"
      {
        "evidence names no app" => { app: nil },
        "evidence is stale: app_revision a does not match HEAD abcdef12" => { app_revision: "a" },
        "the app has no git commit to compare the evidence with" => { head: nil },
        "evidence is for the app at first/shop/, not second/shop/" => { app_root: "first/shop/", at: "second/shop/" },
        "evidence is for the app at first/shop/, not the repository's root" => { app_root: "first/shop/" },
        "evidence does not name the app's folder in the repository" => { app_root: nil },
        "evidence is stale: sigfactory revision (none) does not match 11112222" => { revision: nil },
        "verification evidence has impossible totals: 3 verified of 2 generated" => { verified: 3 },
        "verification evidence has impossible totals: -1 verified of 2 generated" => { verified: -1 },
        "verification evidence has impossible totals: 1 verified of 0 generated" => { generated: 0 },
        "verification did not complete: ran out of time" => { failure: "ran out of time" }
      }.each do |reason, changes|
        refused = read.call(**changes)
        assert_equal [nil, nil, nil, reason], [refused.percentage, refused.verified, refused.total, refused.reason]
      end
    end
  end

  # A gem kept in an app repository has no commit of its own.
  def test_only_a_checkout_of_its_own_gives_the_revision_of_sigfactory
    Dir.mktmpdir do |dir|
      vendored = File.join(dir, "vendor/sigfactory")
      FileUtils.mkdir_p(vendored)
      File.write(File.join(vendored, "a.rb"), "")
      git = ->(*command) { system("git", "-C", dir, "-c", "user.name=a", "-c", "user.email=a@example.com", "-c", "commit.gpgsign=false", *command, out: File::NULL, exception: true) }
      cli = Sigfactory::CLI.allocate
      assert_nil cli.send(:own_revision, dir)
      git.("init", "-q")
      git.("add", ".")
      git.("commit", "-q", "-m", "a")
      assert_match(/\A\h{40}\z/, cli.send(:own_revision, dir))
      assert_nil cli.send(:own_revision, vendored)
    end
  end
  private

  def write_evidence(path, app:, app_revision:, revision:, verified:, generated:, app_root: "")
    File.write(path, JSON.generate({
      "format" => 1,
      "app" => app,
      "app_revision" => app_revision,
      "app_root" => app_root,
      "revision" => revision,
      "measured" => true,
      "failure" => nil,
      "totals" => { "verified" => verified, "generated" => generated }
    }))
  end
end
