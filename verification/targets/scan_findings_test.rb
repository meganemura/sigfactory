# frozen_string_literal: true

require "minitest/autorun"
require_relative "scan_findings"

class ScanFindingsTest < Minitest::Test
  ROOT = File.join(__dir__, "codetriage")

  def rows
    skip "CodeTriage submodule unavailable" unless File.file?(File.join(ROOT, "app/models/repo.rb"))
    JSON.load_file(File.join(__dir__, "../../docs/research/2026-12/20-scan.json"))
  end

  def test_replay
    result = ScanFindings.replay(ROOT, rows)
    assert_equal 2, result[:candidates]
    assert_equal ["Repo#repo_path"], result[:findings].map { _1[:key] }
    assert_equal ["Repo#github_url"], result[:skipped].map { _1[:key] }
  end

  def test_stale_or_misattributed
    assert_raises(RuntimeError) { ScanFindings.replay(ROOT, rows.take(1)) }
    %w[digest key line arg].each do |field|
      trace = rows
      trace.last["evidence"]["site"][field] = "wrong"
      assert_raises(RuntimeError) { ScanFindings.replay(ROOT, trace) }
    end
  end

  def test_another_model
    source = "class Item; def url; File.join('items', slug); end; end"
    sites = FindingCandidates.extract(source, "item.rb")
    assert_equal ["Item#url", "items", "slug"], sites.fetch(0).values_at("key", "prefix", "arg")
    ["self.slug", "slug()", "@slug", "slug || 'x'", "ready ? slug : nil"].each do |arg|
      assert_empty FindingCandidates.extract(source.sub("slug", arg), "item.rb")
    end
    ["def url(slug)", "def self.url", "def url; prepare"].each do |signature|
      assert_empty FindingCandidates.extract(source.sub("def url", signature), "item.rb")
    end
  end
end

class GeneralScanTest < Minitest::Test
  APP = File.join(__dir__, "fixtures/argument")

  def trace
    JSON.load_file(File.join(APP, "trace.json"))
  end

  def test_intercept_before_later_argument_and_dispatch
    result = ScanFindings.replay(APP, trace)
    assert_equal ["self.render_preview"], result[:findings].map { _1[:before] }
    assert_equal "verified", result[:findings].first[:status]
    data = trace
    evidence = data.fetch("general").first.fetch("evidence")
    evidence["control"]["intercepted"] = "later"
    assert_raises(RuntimeError) { ScanFindings.replay(APP, data) }
    evidence["control"]["intercepted"] = "missing_title"
    evidence["observed"]["lookup"]["ready"] = false
    assert_raises(RuntimeError) { ScanFindings.replay(APP, data) }
  end

  def test_shapes
    scan = lambda do |call|
      FindingCandidates.extract("class Item; def url; #{call}; end; end", "item.rb", general: true)
    end
    assert_equal ["Printer.format", 1, "title"], scan.call("Printer.format(1, title)").first.values_at("outer", "index", "arg")
    assert_equal "self.display", scan.call("self.display(title)").first["outer"]
    ["self&.display(title)", "printer.display(title)", "display(prepare(), title)",
     "display(*titles, title)", "display(title) {}", "display(@title)", "display(self.title)",
     "display(title())", "display(url)"].each { |call| assert_empty scan.call(call), call }
  end

  def test_codetriage
    skip "CodeTriage submodule unavailable" unless File.file?(File.join(ScanFindingsTest::ROOT, "app/models/repo.rb"))
    saved = JSON.load_file(File.join(__dir__, "../../docs/research/2026-12/20-general.json"))
    result = ScanFindings.replay(ScanFindingsTest::ROOT, saved)
    assert_equal 4, result[:candidates]
    assert_equal ["Repo#repo_path"], result[:findings].map { _1[:key] }
    assert_equal 3, result[:skipped].length
  end
end

class SequenceScanTest < Minitest::Test
  APP = File.join(__dir__, "fixtures/sequence")

  def trace
    JSON.load_file(File.join(APP, "trace.json"))
  end

  def scan(body)
    FindingCandidates.extract("class Item; def preview; #{body}; end; end", "item.rb", general: :sequence)
  end

  def test_sequence_replay
    site = trace.fetch("sequence").first.fetch("site")
    assert_equal [2, 1], site.values_at("position", "following")
    assert_equal [["bind", "label"], ["copy", "format", "label"], ["read", "format"]], site.fetch("steps")
    result = ScanFindings.replay(APP, trace)
    assert_equal ["Sigfactory.MissingArgument.sequence_missing"], result[:findings].map { _1[:theorem] }
    changed = trace
    changed["sequence"].first["site"]["steps"].reverse!
    assert_raises(RuntimeError) { ScanFindings.replay(APP, changed) }
  end

  def test_lean_rejects_a_copy_before_its_source
    evidence = trace["sequence"].first["evidence"]
    error = assert_raises(RuntimeError) do
      CheckFinding.check("missing_title", "self.render_preview", 7, nil, evidence,
                         steps: [["copy", "format", "label"], ["bind", "label"]])
    end
    assert_includes error.message, "Finding.lean"
  end

  def test_exclude_unproven_prefixes_and_shadowed_locals
    ["return; render(title)", "raise; render(title)", "x = fetch(); render(x, title)",
     "x = @value; render(x, title)", "title = nil; render(title)",
     "x = 1 if flag; render(x, title)", "x = 1; render(title) rescue nil",
     "x = 1; render(title); ensure; cleanup", "render(title)"].each do |body|
      assert_empty scan(body), body
    end
    assert_equal [["bind", "x"], ["literal"], ["read", "x"]],
                 scan("x = false; render(1, x, title); later").first.fetch("steps")
  end
end
