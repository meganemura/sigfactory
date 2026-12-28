# frozen_string_literal: true

# A checked count is always tied to its own population, run and review state.
require "minitest/autorun"
require "tmpdir"
require_relative "dashboard"
require_relative "coverage_summary"
require_relative "../targets/keep_runs"

class ProgressTest < Minitest::Test
  def example
    { "verified" => %w[a b], "registry" => ["x"], "record_interface" => ["y"],
      "declared" => 1, "survivors" => 5, "withdrawn" => 3,
      "contract_methods" => { "verified" => 2, "total" => 4 },
      "generated_methods" => { "verified" => 2, "total" => 20 } }
  end

  def run_for(report, pending: 0, status: 0)
    row = { "status" => status, "kpi" => { "shop_rbs" => report, "verified_rbs" => report } }
    Dashboard::Run.new(name: "sample", at: Time.utc(2026), sigfactory: "f" * 40,
                       targets: { "codetriage" => row }, pending:)
  end

  def test_the_top_of_the_page_links_the_learning_pages_in_both_languages
    page = Dashboard.page([])
    assert_includes page, %(href="./learn/")
    assert_includes page, %(href="./learn/ja/")
  end

  def test_first_check_before_evidence_in_both_languages
    english = Dashboard.page([])
    [english, Japanese.page(english).first].each do |html|
      steps = %w[the-typo.html id="generate" a-promise.html id="generation" class="app-tests" id="research" id="kpis"]
      offsets = steps.map { |step| html.index(step) }
      assert_equal offsets.sort, offsets
      assert_includes html, '<details class="topic"><summary>'
      assert_equal html.scan("<details").size, html.scan("</details>").size
    end
  end

  def test_required_comparisons_after_attachment
    row = CoverageSummary.of(example)
    kpi = {}
    document = { "target" => "lobsters", "kpi" => kpi }
    assert_equal %w[verified_rbs], CoverageSummary.missing(document)
    [nil, {}, { "status" => "failed" }, row.merge("generated" => 0), row.merge("generated" => 1),
     row.merge("contracts" => 3), row.merge("registry" => 1.0), row.merge("withdrawn" => -1),
     row.except("interface")].each do |invalid|
      kpi["verified_rbs"] = invalid
      assert_equal %w[verified_rbs], CoverageSummary.missing(document)
    end
    kpi["verified_rbs"] = row.merge("verified" => 0, "contracts" => 2)
    assert_empty CoverageSummary.missing(document)
    document["target"] = "codetriage"
    assert_equal %w[shop_rbs], CoverageSummary.missing(document)
    kpi["shop_rbs"] = row
    assert_empty CoverageSummary.missing(document)
  end

  def test_history_does_not_publish_method_lists
    aggregate = CoverageSummary.of(example)
    assert_equal 2, aggregate.fetch("verified")
    refute_includes aggregate.values, %w[a b]
    assert_raises(RuntimeError) { CoverageSummary.of(example.merge("registry" => [])) }
    Dir.mktmpdir do |dir|
      path = File.join(dir, "document.json")
      File.write(path, JSON.generate("target" => "codetriage", "status" => 0, "kpi" => {}))
      File.write(File.join(dir, "verified_rbs.json"), JSON.generate(aggregate))
      CoverageSummary.attach(path, dir)
      document = JSON.parse(File.read(path))
      line = KeepRuns.line("2026-01-01T0000Z-abcdef0", [document])
      assert_equal aggregate, line.dig("targets", "codetriage", "kpi", "verified_rbs")
    end
  end

  def test_failed_and_pending_points_do_not_replace_reviewed_values
    checked = run_for(CoverageSummary.of(example))
    pending = run_for(CoverageSummary.of(example).merge("generated" => 10), pending: 1)
    page = Dashboard.progress([checked, pending], ["codetriage"])
    assert_includes page, "10.00%"
    assert_includes page, "50.00%"
    assert_includes page, "20.00%"
    assert_includes page, "awaits review"
    assert_equal "10.00%", Dashboard.shop_badge([checked, pending])["message"]
    failed = run_for({ "status" => "failed" })
    page = Dashboard.progress([checked, failed], ["codetriage"])
    assert_includes page, "Latest check failed"
    assert_includes page, "Check failed"
    assert_equal "not measured", Dashboard.shop_badge([checked, failed])["message"]
  end

  def test_finding_is_scoped_and_separate_from_coverage
    page = Dashboard.progress([], ["codetriage"])
    assert_includes page, "Verified RBS Generation"
    assert_includes page, %q[href="#finding"]
    section = page.split(%q[id="finding">]).last.split("</article>").first
    refute_includes section, "Repo.new.repo_path"
    assert_includes section, "Production reachability"
    assert_includes section, "observed lookup order"
    refute_includes section, "class=\"scores\""
  end

  def test_behavior_demo_is_distinct_from_reviewed_measurements
    page = Dashboard.page([])
    assert_includes page, "Verified Ruby Development"
    assert_includes page, "Review behavior,"
    assert_includes page, "The verdicts are simulated."
    assert_includes page, "No automated merge decisions today"
    assert_includes page, "docs/research/behavioral-review.md"
    assert_operator page.index('id="verified"'), :<, page.index('id="review"')
    assert_includes page, "Reference measurement"
  end

  def test_generation_separates_scope_status_and_provenance
    zero = { "typed" => 0, "total" => 3 }
    samples = { "campfire" => { "pin" => "a" * 40, "sha" => "b" * 40, "at" => "<x>",
                               "default" => { "results" => zero, "partial" => true,
                                              "calls" => { "typed" => 1, "total" => 3 } } },
                "writebook" => {} }
    page = Dashboard.page([], samples:, preliminary: true)
    assert_operator page.index('id="generate"'), :<, page.index('id="generation"')
    assert_operator page.index('id="generation"'), :<, page.index('id="research"')
    assert_includes page, "Preliminary measurements"
    section = page.split('id="generation"').last.split("</section>").first
    ["Partial check", "Measurement failed", "Not measured", "0.00%", "33.33%", "1 / 3",
     "aaaaaaaa", "bbbbbbbb", "&lt;x&gt;"].each { assert_includes section, _1 }
    refute_includes section.split("<details").last, "33.33%"
    assert_equal "Unavailable", Dashboard.generation_cell("typed" => 4, "total" => 3)
    assert_equal "No slots", Dashboard.generation_cell("typed" => 0, "total" => 0)
  end

  def test_example_tracks_shop_signature
    customer = File.read(File.expand_path("../../test/fixture/shop/sig/sigfactory/customer.rbs", __dir__))
    reader = customer.lines.find { _1.include?("def last_order:") }.strip
    assert_includes Dashboard.page([]), reader.gsub(">", "&gt;")
  end

  def test_page_icon_and_badge
    Dir.mktmpdir do |folder|
      Dashboard.build("", folder)
      html = File.read(File.join(folder, "index.html"))
      assert_includes html, '<link rel="icon" type="image/svg+xml" href="./sigfactory.svg">'
      assert_includes html, '<img src="./sigfactory.svg"'
      assert_equal File.read(File.expand_path("../../docs/sigfactory.svg", __dir__)), File.read(File.join(folder, "sigfactory.svg"))
      badge = JSON.parse(File.read(File.join(folder, "badge-verified.json")))
      assert_equal Dashboard.shop_badge([]), badge
    end
  end

  def test_zero_and_absent
    assert_nil Dashboard.percent({ "status" => "checked", "generated" => 0, "verified" => 0 }, "generated")
    assert_equal "0.00%", Dashboard.percent({ "status" => "checked", "generated" => 3, "verified" => 0 }, "generated")
    assert_includes Dashboard.page([]), "Reference measurement"
    assert_includes Dashboard.applications([], []), "Not measured"
  end

  def test_an_app_with_no_sample_is_not_measured
    Dir.mktmpdir do |dir|
      history = File.join(dir, "kpi.jsonl")
      reviews = File.join(dir, "review.json")
      samples = File.join(dir, "generation.jsonl")
      out = File.join(dir, "site")
      File.write(history, "")
      File.write(reviews, '{"pending":[]}')
      File.write(samples, "")
      script = File.expand_path("dashboard.rb", __dir__)
      assert system("ruby", script, history, out, reviews, samples)
      html = File.read(File.join(out, "index.html"))
      section = html.split('id="generation"').last.split("</section>").first
      assert_includes section, "Not measured"
      refute_includes section, "Measurement failed"
      refute_includes section, "0.00%"
    end
  end
end
