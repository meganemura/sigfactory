# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "pages_sample"

class PagesSampleTest < Minitest::Test
  def test_resource_samples_only_accept_elapsed_seconds_and_peak_kib
    Dir.mktmpdir do |dir|
      file = File.join(dir, "stats.time")
      File.write(file, "1.23 2048\n")
      assert_equal({ seconds: 1.23, peak_kib: 2048 }, PagesSample.resources(file))
      File.write(file, "0,02 4096\n")
      assert_equal({ seconds: 0.02, peak_kib: 4096 }, PagesSample.resources(file))
      File.write(file, "diagnostic\n0.20 4096\n")
      assert_nil PagesSample.resources(file)
    end
  end

  def test_partial_check_retains_default_when_the_experiment_fails
    Dir.mktmpdir do |app|
      %w[app db sig/sigfactory config].each { FileUtils.mkdir_p(File.join(app, _1)) }
      File.write("#{app}/Gemfile.lock", "    steep (2.1.0)\n    rails (8.2.0.alpha)\n    scarp (0.4.11-x86_64-linux-gnu)\n")
      File.write("#{app}/app/a.rb", "class A; def f(x); end; end")
      File.write("#{app}/sig/sigfactory/a.rbs", "class A\n def f: (untyped) -> String\nend")
      calls = { typed: 2, total: 3, incomplete: false, reason: "private" }
      values = { typed: 1, total: 3, files: 2, unread: [], templates_left_out: 0, extra: "private" }
      stats = JSON.generate(value_coverage: values, type_coverage: { typed: 1, total: 1 }, call_coverage: calls)
      asked = nil
      responses = lambda do |_, command, *args, **|
        case command
        when "stats"
          asked = args
          stats
        when "check" then JSON.generate(id: "Sigfactory::NotChecked", message: "private")
        else raise "experiment failed"
        end
      end
      output = "#{app}/sample.json"
      sampler = PagesSample.dup
      sampler.define_singleton_method(:read, responses)
      capture_io { assert_raises(RuntimeError) { sampler.run(app, "a", "b", output) } }
      # With db/ in it, stats counts methods that the inventory does not.
      assert_equal %w[--frozen --json app], asked
      report = JSON.parse(File.read(output))
      assert_equal "8.2.0.alpha", report.dig("versions", "rails")
      assert_equal "2.1.0", report.dig("versions", "steep")
      assert_equal "0.4.11", report.dig("versions", "scarp")
      refute_includes File.read(output), "x86_64"
      assert_equal true, report.dig("default", "partial")
      assert_equal 1, report.dig("default", "total", "typed")
      assert_equal 2, report.dig("default", "total", "total")
      refute report.key?("body")
      refute_includes File.read(output), "private"
    end
  end

  def test_a_missing_test_file_cannot_improve_the_share
    Dir.mktmpdir do |app|
      %w[app config test].each { FileUtils.mkdir_p(File.join(app, _1)) }
      File.write("#{app}/app/a.rb", "")
      File.write("#{app}/test/a_test.rb", "")
      sampler = PagesSample.dup
      asked = nil
      sampler.define_singleton_method(:read) do |_, *args|
        asked = args
        JSON.generate(value_coverage: { typed: 1, total: 1, files: 1, unread: [], templates_left_out: 0 })
      end
      assert_equal({ "reason" => "file_count_mismatch" }, sampler.with_tests(app))
      assert_equal %w[stats --json app test], asked
      assert_includes File.read("#{app}/config/sigfactory.rb"), "Sigfactory.check_tests = true"
    end
  end

  def test_the_forms_behind_switches_are_measured_after_the_inference
    Dir.mktmpdir do |app|
      %w[app sig/sigfactory config].each { FileUtils.mkdir_p(File.join(app, _1)) }
      File.write("#{app}/Gemfile.lock", "    steep (2.1.0)\n")
      File.write("#{app}/app/a.rb", "class A; def f(x); end; end")
      File.write("#{app}/sig/sigfactory/a.rbs", "class A\n def f: (untyped) -> String\nend")
      values = { typed: 1, total: 3, files: 2, unread: [], templates_left_out: 0, extra: "private" }
      stats = JSON.generate(value_coverage: values, type_coverage: { typed: 1, total: 1 }, call_coverage: { typed: 2, total: 3, incomplete: false })
      Dir.mkdir("#{app}/test")
      File.write("#{app}/test/example.rb", "")
      ran = []
      responses = lambda do |_, command, *, switches: {}, **|
        ran << [command, switches["SIGFACTORY_BOT_RESULTS"]]
        if command == "rbs" && !switches.empty?
          File.write("#{app}/sig/sigfactory/a.rbs", "module Sigfactory\n interface _Needs_b\n  def b: (*untyped, **untyped) ?{ (*untyped) -> untyped } -> untyped\n end\nend\nclass A\n def f: (::Sigfactory::_Needs_b) -> String\nend")
        end
        command == "stats" ? stats : ""
      end
      output = "#{app}/sample.json"
      sampler = PagesSample.dup
      sampler.define_singleton_method(:read, responses)
      sampler.define_singleton_method(:test_calls) { |_| { typed: ran.length } }
      capture_io { sampler.run(app, "a", "b", output) }
      assert_equal [["stats", nil], ["check", nil], ["rbs", nil], ["stats", nil], ["check", nil], ["rbs", "1"], ["stats", "1"], ["check", "1"], ["stats", nil]], ran
      report = JSON.parse(File.read(output))
      assert_equal 33.33, report.dig("value_coverage", "percentage")
      refute_includes report.to_s, "private"
      assert_equal 8, report.dig("test_calls", "typed")
      assert_equal [[1, 0, 2], [1, 0, 2], [1, 1, 2]], report.values_at("default", "body", "forms").map { _1["total"].values_at("typed", "interface", "total") }
    end
  end
end
