# frozen_string_literal: true

# Synthetic consumer regressions. Run from the checkout under test with
# bundle exec ruby -Ilib /path/to/replay.rb. No proof or KPI is produced.
require "minitest/autorun"
require "tmpdir"
require "sigfactory/stats"

class CoverageInputs < Minitest::Test
  APP = "abcdef1234" * 4
  TOOL = "9876543210" * 4

  def read(**changes)
    report = {
      format: 1, measured: true, failure: nil, app: "sample", app_revision: APP,
      revision: TOOL, totals: { verified: 1, generated: 2 }
    }.merge(changes)
    Dir.mktmpdir do |root|
      path = File.join(root, "report.json")
      File.write(path, JSON.generate(report))
      Sigfactory::Stats.verified_coverage(path, app_name: "sample", app_revision: APP, sigfactory_revision: TOOL)
    end
  end

  def test_measured
    assert_equal 50.0, read.percentage
    assert_equal 0.0, read(totals: { verified: 0, generated: 2 }).percentage
    assert_equal 100.0, read(totals: { verified: 2, generated: 2 }).percentage
  end

  def test_empty
    result = read(totals: { verified: 0, generated: 0 })
    assert_equal 0, result.total
    assert_nil result.percentage
    refute_nil result.reason
  end

  {
    failed: { measured: false, failure: "incomplete" },
    conflicting: { failure: "incomplete" },
    other_app: { app: "other" },
    unnamed: { app: nil },
    prefix: { app_revision: APP[0] },
    stale: { app_revision: "f" * 40 },
    negative: { totals: { verified: -1, generated: 2 } },
    negative_total: { totals: { verified: 0, generated: -1 } },
    excess: { totals: { verified: 3, generated: 2 } },
    impossible_empty: { totals: { verified: 1, generated: 0 } }
  }.each do |name, changes|
    define_method("test_#{name}") do
      result = read(**changes)
      assert_nil result.percentage
      assert_nil result.verified
      assert_nil result.total
      refute_nil result.reason
    end
  end
end
