# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "compare"

class CompareTest < Minitest::Test
  def test_only_unique_untyped_returns_change
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "sig/sigfactory"))
      File.write(File.join(dir, "sig/sigfactory/shop.rbs"), <<~RBS)
        class ::Shop
          private def total: (String code) ?{ (Integer) -> untyped } -> untyped
          def fixed: () -> ::String
          def many: () -> untyped
                  | (String code) -> untyped
          def self.open: () -> untyped
        end
      RBS
      output = File.join(dir, "delta.rbs")
      proposed = %w[total fixed many open missing].to_h { |name| [["Shop", name], "::Integer"] }
      assert_equal Set[["Shop", "total"]], write_changes(dir, proposed, output)
      assert_includes File.read(output), "private def total: (String code) ?{ (Integer) -> untyped } -> ::Integer"
    end
  end

  def test_monitor_failures_cannot_count_as_clean_runs
    Dir.mktmpdir do |dir|
      file = File.join(dir, "watch.log")
      File.write(file, %({"summary":{"checks":0,"calls":1}}\n))
      assert_raises(RuntimeError) { observations(file) }
      File.write(file, %({"trouble":{}}\n{"summary":{"checks":1,"calls":1}}\n))
      assert_raises(RuntimeError) { observations(file) }
    end
  end

  def test_called_without_a_normal_return
    Dir.mktmpdir do |dir|
      path = File.join(dir, "worker.jsonl")
      row = { "where" => "return", "method" => "Shop#total", "declared" => "bool | bool", "calls" => 2 }
      File.write(path, JSON.generate(narrow: row) + "\n")
      candidates = { %w[Shop total] => "bool", %w[Shop other] => "bool" }
      capture_io do
        assert_equal Set[%w[Shop total]], normal_returns(dir, candidates.keys.to_set, candidates)
      end
      assert_raises(RuntimeError) { normal_returns(dir, Set.new, candidates) }
      assert_raises(RuntimeError) { normal_returns(dir, candidates.keys.to_set, candidates.transform_values { "nil" }) }
    end
  end
end
