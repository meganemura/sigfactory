# frozen_string_literal: true

require "minitest/autorun"
require_relative "check_finding"

class CheckFindingTest < Minitest::Test
  def setup
    record = File.expand_path("../../docs/research/2026-12/20-finding.json", __dir__)
    @data = JSON.load_file(record).fetch("evidence")
  end

  def test_source_needs_a_bare_read
    source = "class Repo; def repo_path; File.join 'repos', path; end; end"
    assert_equal ["path", "File.join", 1], CheckFinding.expression(source)
    ["self.path", "@path", "path()", "'path'"].each do |replacement|
      assert_raises(RuntimeError) { CheckFinding.expression(source.sub(", path", ", #{replacement}")) }
    end
  end

  def test_prediction_does_not_read_the_exception
    observed = @data.fetch("observed")
    assert_equal [false] * 4, CheckFinding.lookup(observed.slice("lookup"))
    %w[defined generated matched responds].each do |name|
      changed = observed.fetch("lookup").merge(name => true)
      assert CheckFinding.lookup("lookup" => changed).any?
    end
    assert CheckFinding.lookup(@data.fetch("control")).any?
    assert CheckFinding.lookup("lookup" => observed.fetch("lookup").merge("handlers" => ["Custom"])).any?
  end

  def test_replay_and_counterexamples
    file = File.join(__dir__, "codetriage/app/models/repo.rb")
    skip "CodeTriage submodule unavailable" unless File.file?(file)
    text = File.binread(file)
    assert_equal "verified", CheckFinding.verify(text, @data)[:status]
    assert_raises(RuntimeError) { CheckFinding.verify(text + "\n", @data) }
    %w[observed control].each do |which|
      data = Marshal.load(Marshal.dump(@data))
      data[which]["events"] = []
      assert_raises(RuntimeError) { CheckFinding.verify(text, data) }
    end
    @data["observed"]["outcome"]["name"] = "other"
    assert_raises(RuntimeError) { CheckFinding.verify(text, @data) }
  end
end
