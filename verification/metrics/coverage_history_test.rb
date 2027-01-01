# frozen_string_literal: true

# The kept samples and the charts drawn from them, from invented counts.
require "minitest/autorun"
require "tmpdir"
require_relative "dashboard"
require_relative "keep_samples"

class CoverageHistoryTest < Minitest::Test
  PIN = "e" * 40

  def test_only_a_complete_reviewed_test_run_replaces_the_first_measurement
    calls = { "typed" => 6, "interface" => 1, "untyped" => 2, "error" => 1, "total" => 10, "files" => 3,
              "unread" => 0, "check_tests" => true, "infer_types" => false, "check_templates" => true }
    targets = Dashboard::APPS.to_h { [_1, { "sample_run" => "123", "test_calls" => calls }] }
    run = Dashboard::Run.new(name: "sample", at: Time.utc(2026, 12, 27), sigfactory: "a" * 40, targets:)
    assert_nil Dashboard.reviewed_tests([run.with(targets: targets.except("lobsters"))])
    assert_nil Dashboard.reviewed_tests([run.with(pending: 1)])
    assert_nil Dashboard.reviewed_tests([run.with(targets: { "lobsters" => {} })])
    [{ "unread" => 1 }, { "total" => 0 }, { "typed" => -1 }, { "typed" => 7 }, { "infer_types" => true },
     { "check_tests" => false }, { "check_templates" => false }, { "files" => 0 }].each do |bad|
      changed = run.with(targets: targets.merge("campfire" => targets.fetch("campfire").merge("test_calls" => calls.merge(bad))))
      assert_equal run, Dashboard.reviewed_tests([run, changed])
    end
    html = Dashboard.app_and_tests({}, test_run: Dashboard.reviewed_tests([run]))
    assert_includes html, "24 / 40"
    assert_includes html, "60.0%"
    refute_includes html, "b981288"
    assert_includes html, "2026-12-27 UTC"
    assert_includes html, "aaaaaaaa"
    japanese, missing = Japanese.page(html)
    assert_empty missing
    assert_includes japanese, "レビューが済んだ最新の計測"
  end

  def test_value_counts_keep_the_setting_and_drop_paths_at_both_boundaries
    input = sample("a", "2026-12-20T01:00:00Z")
    raw = { "typed" => 2, "total" => 3, "files" => 2, "unread" => [], "templates_left_out" => 1 }
    counts = ValueCounts.from_stats(raw)
    assert_equal 66.66, counts["percentage"]
    input["body"]["value_coverage"] = counts.merge("percentage" => 100, "extra" => "private")
    input["value_coverage"] = counts.merge("extra" => "private")
    input["value_measured_at"] = "2026-12-20T01:05:00Z"
    row = KeepSamples.line("writebook", input)
    refute row["off"].key?("value_coverage")
    assert_equal counts.merge("infer_types" => true, "check_tests" => true, "measured_at" => input["value_measured_at"]), row["value_coverage"]
    assert_equal counts, row["on"]["value_coverage"]

    partial = ValueCounts.from_stats(raw.merge("unread" => ["private"]))
    assert_equal "unread_files", partial["reason"]
    refute partial.key?("percentage")
    refute_includes partial.to_s, "private"
    assert_equal "no_places", ValueCounts.from_stats(raw.merge("typed" => 0, "total" => 0))["reason"]
    assert_equal({ "reason" => "unsupported" }, ValueCounts.from_stats("total" => nil, "reason" => "private"))
    assert_raises(ArgumentError) { ValueCounts.extract(counts.merge("typed" => 4)) }
    assert_raises(ArgumentError) { ValueCounts.extract(counts.merge("unread" => ["private"])) }
  end

  def test_only_the_first_workflow_attempt_can_stamp_new_samples
    Dir.mktmpdir do |dir|
      input = sample("a", "2026-12-20T01:00:00Z").merge("sample_run" => "999")
      File.write(File.join(dir, "lobsters.json"), JSON.generate(input))
      kept = ->(try) { KeepSamples.keep(dir, dir, run_id: "123", attempt: try).first }
      assert_equal "123", kept.call("1")["sample_run"]
      refute kept.call("2").key?("sample_run")
      refute kept.call(nil).key?("sample_run")
    end
  end

  def test_same_commit_does_not_join_test_counts_from_different_workflow_runs
    calls = { "interface" => 0, "untyped" => 10, "error" => 0, "files" => 3, "unread" => 0,
              "check_tests" => true, "infer_types" => false, "check_templates" => true }
    rows = Dashboard::APPS.map.with_index do |app, i|
      n = i == 3 ? 26 : 1
      { "target" => app, "at" => format("2026-12-%02dT00:00:00Z", n), "sha" => "b" * 40,
        "test_calls" => calls.merge("typed" => n, "total" => n + 10) }
    end
    select_run = -> { Dashboard.reviewed_tests(Dashboard.coverage_runs(rows.map { JSON.generate(_1) }.join("\n"))) }
    assert_nil select_run.call
    rows.each { _1["sample_run"] = "101" }
    rows.last["sample_run"] = "102"
    assert_nil select_run.call
    rows.last["at"] = "2026-12-01T00:01:00Z"
    assert_nil select_run.call
    rows.last["sample_run"] = "101"
    assert_includes Dashboard.app_and_tests({}, test_run: select_run.call), "29 / 69"
  end

  def test_reviewed_places_skip_pending_and_partial_samples_even_without_forms
    lines = (1..4).map do |n|
      JSON.generate("target" => "lobsters", "at" => "2026-12-0#{n}T00:00:00Z", "sha" => n.to_s * 40,
                    "on" => counts(n, 10).merge("partial" => n == 3))
    end
    runs = Dashboard.coverage_runs(lines.join("\n"))
    runs[-1] = runs.last.with(pending: 1)
    selected = Dashboard.reviewed_places(runs.reverse)
    assert_equal "2" * 40, selected.fetch("lobsters").fetch("sha")
    html = Dashboard.app_and_tests(selected)
    assert_includes html, "2026-12-02"
    assert_includes html, "2 / 10"
    refute_includes html, "4 / 10"
    assert_empty Dashboard.reviewed_places(runs.last(2))
    assert_equal 4, Dashboard.reviewed_places([runs.last.with(pending: 0)]).dig("lobsters", "body", "total", "typed")
  end

  def test_calls_in_tests_are_separate_from_app_places
    apps = Dashboard::APPS.to_h { |app| [app, { "body" => counts(5, 10) }] }
    html = Dashboard.app_and_tests(apps)
    assert_includes html, "20 / 40"
    assert_includes html, "32,937 / 42,446"
    assert_includes html, "77.6%"
    assert_includes html, "7,026 / 8,383"
    apps["lobsters"]["body"]["partial"] = true
    partial = Dashboard.app_and_tests(apps)
    refute_includes partial, "20 / 40"
    assert_includes partial, "No complete reviewed count"
    assert_includes partial, "32,937 / 42,446"
  end

  def counts(typed, total) = KeepSamples::COUNTS.to_h { [_1, { "typed" => typed, "total" => total, "percentage" => 1.0 }] }.merge("partial" => false)

  def sample(sha, at, off: 1, on: 5, total: 10, files: 3, pin: PIN)
    { "at" => at, "sha" => sha * 40, "pin" => pin, "files" => files, "versions" => {},
      "default" => counts(off, total) }.merge(on ? { "body" => counts(on, total) } : {})
  end

  def keep(folder, samples)
    Dir.mktmpdir do |dir|
      samples.each { |app, sample| File.write(File.join(dir, "#{app}.json"), JSON.generate(sample)) }
      KeepSamples.keep(folder, dir)
    end
  end

  # Each run's samples kept in turn, as the workflow does.
  def history(*builds)
    Dir.mktmpdir do |folder|
      builds.each { keep(folder, _1) }
      File.read(File.join(folder, KeepSamples::HISTORY))
    end
  end

  def figure(page, id) = page[/<figure id="#{id}">.*?<\/figure>/m]

  def three
    history({ "lobsters" => sample("a", "2026-12-20T01:00:00Z"), "writebook" => sample("a", "2026-12-20T01:01:00Z") },
            { "lobsters" => sample("b", "2026-12-21T01:00:00Z", on: 6), "writebook" => sample("b", "2026-12-21T01:01:00Z") },
            { "lobsters" => sample("c", "2026-12-22T01:00:00Z", on: 7), "writebook" => sample("c", "2026-12-22T01:01:00Z") })
  end

  def test_a_sample_is_kept_with_both_settings_and_a_rerun_takes_its_place
    text = history({ "lobsters" => sample("a", "2026-12-20T01:00:00Z") }, { "lobsters" => sample("a", "2026-12-20T03:00:00Z", on: 6) })
    rows = text.lines.map { JSON.parse(_1) }

    assert_equal 1, rows.size
    assert_equal({ "typed" => 1, "total" => 10 }, rows[0].dig("off", "total"))
    assert_equal({ "typed" => 6, "total" => 10 }, rows[0].dig("on", "total"))
    refute_includes text, "default"
  end

  def test_test_calls_are_separate_and_partial_samples_have_no_rate
    calls = { "typed" => 10, "interface" => 2, "untyped" => 4, "error" => 1, "total" => 17,
              "files" => 3, "unread" => 1, "check_tests" => true, "infer_types" => false, "check_templates" => true }
    given = sample("a", "2026-12-20T01:00:00Z").merge("test_calls" => calls.merge("percentage" => 59, "path" => "private"))
    row = JSON.parse(history({ "lobsters" => given }))
    assert_equal calls, row["test_calls"]
    assert_equal 1, row.dig("off", "calls", "typed")
    %w[typed check_tests].each do |key|
      given["test_calls"] = calls.merge(key => "private")
      assert_raises(ArgumentError) { history({ "lobsters" => given }) }
    end
  end

  def test_versions_and_costs_are_kept_and_only_as_such
    given = sample("a", "2026-12-20T01:00:00Z").merge("versions" => { "ruby" => "3.4.10", "rails" => "<b>", "other" => "1.0" },
                                                      "init_cost" => { "seconds" => 30.2, "peak_kib" => 5, "more" => 1 })
    row = JSON.parse(history({ "lobsters" => given }))

    assert_equal({ "ruby" => "3.4.10" }, row["versions"])
    assert_equal({ "seconds" => 30.2, "peak_kib" => 5 }, row["init_cost"])
  end

  def test_the_flags_of_scarp_are_kept_and_only_as_such
    given = sample("a", "2026-12-20T01:00:00Z")
    row = JSON.parse(history({ "lobsters" => given.merge("scarp_flags" => ["--split-arguments", "app/zebra.rb", "--Zebra"]) }))
    assert_equal %w[--split-arguments], row["scarp_flags"]
    assert_equal [], JSON.parse(history({ "lobsters" => given.merge("scarp_flags" => []) }))["scarp_flags"]
    refute JSON.parse(history({ "lobsters" => given })).key?("scarp_flags")
  end

  # Lobsters was cut off twice on 2026-12-24, and the sum of the four apps
  # went off the page with it.
  def test_each_app_shows_its_last_whole_sample_with_its_commit
    count = { "typed" => 5, "interface" => 2, "void" => 1, "total" => 10 }
    whole = %w[off on forms].to_h { [_1, { "total" => count }] }
    row = ->(app, sha, settings) { JSON.generate({ "target" => app, "at" => "2026-12-23T22:56:06Z", "sha" => sha * 40, "pin" => "d" * 40, "files" => 1 }.merge(settings)) }
    coverage = [row.("lobsters", "a", whole), row.("lobsters", "b", whole), *Dashboard::APPS.map { row.(_1, "c", _1 == "lobsters" ? whole.except("forms") : whole) }].join("\n")

    samples = Dashboard.samples(coverage)
    cards = Dashboard.typed_cards(samples)
    assert_equal %w[b c c c].map { _1 * 40 }, Dashboard::APPS.map { samples.dig(_1, "sha") }, "the last sample with every setting"
    assert_includes cards, "28 of 40"
    assert_match(/last whole measurement: Lobsters \(.*?bbbbbbbb.*?\), CodeTriage \(.*?cccccccc/, cards)
    assert_empty Dashboard.samples(""), "an app never measured stays out"
  end

  def test_the_share_with_a_type_leads_with_its_parts_and_a_missing_app_leaves_no_sum
    found = sample("a", "2026-12-20T01:00:00Z")
    found["body"]["total"].merge!("interface" => 2, "void" => 1)
    row = JSON.parse(history({ "lobsters" => found }).lines.first)
    assert_equal({ "typed" => 5, "interface" => 2, "void" => 1, "total" => 10 }, row.dig("on", "total"))

    cells = ->(samples) { Dashboard.typed_cards(samples)[/<p class="whole">.*?<ul>/m].gsub(/<[^>]+>/, " ").split }
    assert_equal %w[All four apps 70.0% 28 of 40 Class or value 40.0% 16 Interface only 20.0% 8 void 10.0% 4], cells.(Dashboard::APPS.to_h { [_1, found] })
    assert_equal %w[All four apps Not measured], cells.({ "lobsters" => found })
    refute_includes Dashboard.typed_cards({ "lobsters" => found }), "0 of"
    assert_includes Dashboard.typed_cards({ "lobsters" => found }), %(aria-label="class or value 4, interface only 2, void 1, of 10")
    old = Dashboard::APPS.to_h { [_1, found] }.merge("writebook" => sample("a", "2026-12-20T01:00:00Z"))
    assert_equal %w[All four apps 65.0% 26 of 40 Class or value 50.0% 20 Interface only 15.0% 6 void Not counted apart], cells.(old), "no part of the sum is of three apps alone"
    # The cells and the line over time are the same share.
    assert_equal "<strong>70.00%</strong><span>7 / 10</span><span>incl. 2 by interface only</span><span>incl. 1 <code>void</code></span>", Dashboard.generation_cell(row.dig("on", "total"))
    points = Dashboard.coverage_points(Dashboard.coverage_runs(row.to_json), "lobsters", "on", "total")
    assert_equal [[7, 10]], points.map(&:counts)
  end

  def test_what_is_known_by_its_needs_alone_is_kept_apart_and_named_beside_the_share
    found = sample("a", "2026-12-20T01:00:00Z")
    found["body"]["parameters"]["interface"] = 3
    row = JSON.parse(history({ "lobsters" => found }).lines.first)

    assert_equal({ "typed" => 5, "interface" => 3, "total" => 10 }, row.dig("on", "parameters"))
    assert_equal "<strong>80.00%</strong><span>8 / 10</span><span>incl. 3 by interface only</span>", Dashboard.generation_cell(row.dig("on", "parameters"))
    refute_empty Dashboard.interface_note({ "lobsters" => found })
    assert_empty Dashboard.interface_note({ "lobsters" => sample("a", "2026-12-20T01:00:00Z") })
  end

  def test_a_failed_second_half_and_a_missing_app_are_never_zero
    rows = history({ "lobsters" => sample("a", "2026-12-20T01:00:00Z", on: nil) }).lines.map { JSON.parse(_1) }

    assert_equal ["lobsters"], rows.map { _1["target"] }
    refute rows[0].key?("on")
  end

  # The patch gives types by itself, so the step must not read as a gain.
  def test_a_patched_app_is_said_and_marked_from_its_first_sample
    patched = sample("b", "2026-12-21T01:00:00Z").merge("patch" => "da9bb43d3e5b")
    text = history({ "lobsters" => sample("a", "2026-12-20T01:00:00Z") }, { "lobsters" => patched }, { "lobsters" => patched.merge("sha" => "c" * 40, "at" => "2026-12-22T01:00:00Z") })
    assert_equal [nil, "da9bb43d3e5b", "da9bb43d3e5b"], text.lines.map { JSON.parse(_1)["patch"] }

    page = Dashboard.page([], samples: { "lobsters" => patched }, history: Dashboard.coverage_runs(text))
    found = figure(page, "coverage-slots-lobsters")
    assert_equal 1, found.scan('class="recount"').size
    assert_includes found, "measured with one line changed, which gives it types by itself"
    assert_includes page, %(/blob/#{"b" * 40}/verification/targets/lobsters.patch">one line patched</a>)
    refute_includes Dashboard.page([], samples: { "lobsters" => sample("a", "2026-12-20T01:00:00Z") }), "one line"
    assert_raises(ArgumentError) { history({ "lobsters" => patched.merge("patch" => "<b>") }) }
  end

  def test_a_sample_that_is_not_counts_is_refused
    bad = sample("a", "2026-12-20T01:00:00Z").merge("sha" => "<b>")

    assert_raises(ArgumentError) { history({ "lobsters" => bad }) }
  end

  def test_each_app_has_a_line_for_each_setting
    found = figure(Dashboard.page([], history: Dashboard.coverage_runs(three)), "coverage-slots-lobsters")

    assert_equal 2, found.scan(/<polyline/).size
    assert_includes found, "Inference on: 70% (7 of 10)"
    assert_includes found, "Inference off: 10% (1 of 10)"
    refute_includes found, "recount"
    assert_includes found, %(class="line s2"), "inference on keeps the app's color"
    assert_includes found, %(class="line s0")
  end

  def test_a_commit_where_the_app_was_not_measured_is_a_gap
    text = history(*%w[a b c d e].each_with_index.map do |sha, index|
      at = "2026-12-2#{index}T01:00:00Z"
      { "writebook" => sample(sha, at) }.merge(sha == "c" ? {} : { "lobsters" => sample(sha, at) })
    end)
    page = Dashboard.page([], history: Dashboard.coverage_runs(text))

    assert_equal 4, figure(page, "coverage-slots-lobsters").scan(/<polyline/).size, "each setting's line is in two parts"
    assert_equal 2, figure(page, "coverage-slots-writebook").scan(/<polyline/).size
    assert_includes figure(page, "coverage-slots-lobsters"), "Inference on: not measured"
  end

  def test_a_value_older_than_the_last_commit_says_its_time
    text = three + history({ "writebook" => sample("d", "2026-12-23T01:00:00Z") })
    found = figure(Dashboard.page([], history: Dashboard.coverage_runs(text)), "coverage-slots-lobsters")

    assert_includes found, %(70% <span class="dim">(12-22 01:00 UTC)</span>)
    refute_includes found, "not measured</td>"
  end

  def test_a_change_of_the_files_counted_is_marked
    text = history({ "lobsters" => sample("a", "2026-12-20T01:00:00Z") }, { "lobsters" => sample("b", "2026-12-21T01:00:00Z", total: 20, files: 4) })
    found = figure(Dashboard.page([], history: Dashboard.coverage_runs(text)), "coverage-slots-lobsters")

    assert_equal 1, found.scan('class="recount"').size
    assert_includes found, "From 12-21 01:00 UTC, at the vertical line, the count covers 4 files of the app, and 3 before."
  end

  def test_a_commit_awaiting_review_is_preliminary
    pending = [{ "merge_commit_sha" => "m", "merged_at" => "2026-12-21T12:00:00Z" }]
    Dir.mktmpdir do |dir|
      Dashboard.build("", dir, coverage: three, pending:, ancestor: ->(*) {})
      found = figure(File.read("#{dir}/index.html"), "coverage-slots-lobsters")

      assert_includes found, %(>60%<span class="early-value">preliminary 70% (1 awaiting review)</span>)
      assert_includes found, %(class="line early s2")
    end
  end

  def test_no_kept_sample_draws_no_chart
    refute_includes Dashboard.page([]), "Over time, with inference"
  end
end
