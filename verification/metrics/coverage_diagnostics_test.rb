# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "open3"
require "json"

class CoverageDiagnosticsTest < Minitest::Test
  def test_fixed_categories_keep_measurements_missing
    Dir.mktmpdir do |dir|
      stub = File.join(dir, "timeout")
      File.write(stub, <<~'SH')
        #!/bin/sh
        echo "private marker" >&2
        printf '%s' "$PHASE" > "$SIGFACTORY_VERIFICATION_PHASE_FILE"
        exit "$CODE"
      SH
      File.chmod(0o755, stub)
      out = File.join(dir, "result.json")
      [[124, "compare", "timeout", "compare"], [1, "workspace", "producer", "workspace"],
       [0, "report", "summary", "report"], [1, "private marker", "producer", "unknown"]].each do |code, phase, reason, label|
        env = {"PATH" => "#{dir}:#{ENV.fetch("PATH")}", "PHASE" => phase, "CODE" => code.to_s}
        log, status = Open3.capture2e(env, "bash", File.join(__dir__, "coverage.sh"), out)
        assert status.success?
        assert_includes log, "reason=#{reason} phase=#{label}"
        refute_includes log, "private marker"
        assert_equal({"status" => "failed"}, JSON.parse(File.read(out)))
      end
    end
  end
end
