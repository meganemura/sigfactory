# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "tmpdir"
require "open3"

class CoverageScriptTest < Minitest::Test
  def test_failed_pipeline_keeps_only_failure_evidence
    Dir.mktmpdir do |dir|
      path = File.join(dir, "coverage.json")
      methods = File.join(dir, "coverage-methods.json")
      File.write(File.join(dir, "timeout"), <<~'SH')
        #!/usr/bin/env bash
        printf '%s' "$EVIDENCE" > "$METHODS"
        echo '{"verified":[],"contract_methods":{"total":0,"verified":0},"generated_methods":{"total":2,"verified":0},"registry":[],"record_interface":[],"survivors":0,"declared":0,"withdrawn":0}'
        exit 124
      SH
      File.chmod(0o700, File.join(dir, "timeout"))
      failure = '{"measured":false,"failure":"specific failure"}'
      ['{"measured":true}', "{", failure].each do |evidence|
        env = { "PATH" => "#{dir}:#{ENV.fetch("PATH")}", "EVIDENCE" => evidence, "METHODS" => methods }
        output, status = Open3.capture2e(env, "bash", "verification/metrics/coverage.sh", path)
        assert status.success?, output
        assert_equal "failed", JSON.parse(File.read(path)).fetch("status")
        report = JSON.parse(File.read(methods))
        assert_equal false, report.fetch("measured")
        assert_equal "specific failure", report.fetch("failure") if evidence == failure
        refute File.exist?("#{path}.tmp")
      end
    end
  end
end
