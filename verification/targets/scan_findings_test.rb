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
