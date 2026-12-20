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
    section = page.split(%q[id="finding">]).last.split("</section>").first
    assert_includes section, "Repo.new.repo_path"
    assert_includes section, "Issue.new.repo_name"
    assert_includes section, "NoMethodError"
    assert_includes section, "production request reaches either failure is unknown"
    assert_includes section, "docs/research/verified-findings.md"
    refute_includes section, "class=\"scores\""
  end

  def test_project_goal_and_future_work
    page = Dashboard.progress([], ["codetriage"])
    assert_includes page, "<h1>Verified Ruby Development</h1>"
    assert_includes page, "docs/research/verified-ruby-development.md"
    assert_includes page, "Verified Changes · CodeTriage experiment 1"
    assert_includes page, "docs/research/verified-changes.md"
    assert_includes page, "32 paired setups"
    assert_includes page, "No failing pair became successful"
    assert_includes page, "Verified Refactoring · Long-term goal"
    %w[verified finding changes refactoring].each do |id|
      assert_includes page, %Q[href="##{id}"]
      assert_equal 1, page.scan(%Q[id="#{id}"]).length
    end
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
end
