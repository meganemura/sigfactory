# frozen_string_literal: true

require "test_helper"

class RangeResultTest < Minitest::Test
  def test_agreement_requires_coverage_and_checks_every_compatible_alternative
    Dir.mktmpdir do |root|
      Probe.write(root, "Steepfile", "target :probe do\n  check 'probe.rb'\n  signature 'probe.rbs'\nend\n")
      Probe.write(root, "probe.rb", "class Slots; end\n")
      Probe.write(root, "probe.rbs", <<~RBS)
        class Slots
          def self.ok: (Integer | String, ?Numeric) -> Time
                     | (Integer, Integer, Integer) -> String
          def self.partial: (String) -> Time
          def self.ambiguous: (Integer) -> Time
                            | (String) -> String
          def self.reverse: (String) -> String
                          | (Integer) -> Time
          def self.keyword: (Integer, zone: String) -> Time
        end
      RBS
      project = Sigfactory::ScarpProject.new(root)
      check = ->(name, count) { project.send(:range_agreement?, "::Slots", name, count, "::Time") }
      assert check.call(:ok, 2)
      refute check.call(:ok, 3)
      refute check.call(:partial, 1)
      refute check.call(:ambiguous, 1)
      refute check.call(:reverse, 1)
      refute check.call(:keyword, 1)
      refute check.call(:missing, 1)
      assert project.send(:range_agreement?, "::Time", :utc, 6, "::Time")
      refute project.send(:range_agreement?, "::Time", :utc, 8, "::Time")
    end
  end

  def test_independent_block_result_on_an_integer_range
    key = "SIGFACTORY_GENERIC_TAIL"
    old = ENV[key]
    skip unless Sigfactory::ScarpProject.available? && Sigfactory::ScarpProject.results_supported?

    Dir.mktmpdir do |root|
      Probe.write(root, "Steepfile", "target :probe do\n  check 'probe.rb'\n  signature 'probe.rbs'\nend\n")
      Probe.write(root, "probe.rbs", <<~RBS)
        class Slots
          def known: () -> untyped
          def unknown: (untyped) -> untyped
          def skipped: () -> untyped
          def early: () -> untyped
        end
      RBS
      Probe.write(root, "probe.rb", <<~SOURCE)
        class Slots
          def known = (1..5).map { |i| Time.at(i) }
          def unknown(x) = (1..5).map { |i| Time.at(x) }
          def skipped = (1..5)&.map { |i| Time.at(i) }
          def early = (1..5).map { |i| next Time.at(i) }
        end
      SOURCE
      project = Sigfactory::ScarpProject.new(root)
      read = -> { project.results.to_h { |row| [row.name, row.body] } }
      ENV[key] = "0"
      base = read.call
      assert_equal "::Array[untyped]", base.fetch("known")
      ENV[key] = "range_result"
      assert_equal base.merge("known" => "::Array[::Time]"), read.call
      # A single method name can hide a new, conflicting overload.
      # Exercise both direct reuse and the workspace reread sequence.
      signature = File.join(root, "probe.rbs")
      baseline = File.read(signature)
      overlay = "class Time\n  def self.at: (String) -> String | ...\nend\n"
      [false, true].each do |workspace|
        File.write(signature, baseline + overlay)
        project.reread_signatures(["probe.rbs"]) if workspace
        refute_equal "::Array[::Time]", read.call.fetch("known")
        File.write(signature, baseline)
        project.reread_signatures(["probe.rbs"]) if workspace
        assert_equal "::Array[::Time]", read.call.fetch("known")
      end
      # A check with the experiment off must invalidate its builder too.
      ENV[key] = "0"
      File.write(signature, baseline + overlay)
      project.reread_signatures(["probe.rbs"])
      read.call
      ENV[key] = "range_result"
      refute_equal "::Array[::Time]", read.call.fetch("known")
      File.write(signature, baseline)
      assert_equal "::Array[::Time]", read.call.fetch("known")
      file = project.send(:files_with_results).fetch("probe.rb")
      entry = file.fetch("calls").find { _1["method_name"] == "map" && _1.dig("start", "line") == 2 }
      original = entry.dup
      [{ "method_decls" => ["::Range#map"] }, { "chosen_by_untyped" => true }, { "kind" => "error" }].each do |change|
        entry.replace(original.merge(change))
        ENV[key] = "0"
        held = read.call
        ENV[key] = "range_result"
        assert_equal held, read.call
        refute_equal "::Array[::Time]", held.fetch("known")
      end
      entry.replace(original)
      inner = file.fetch("calls").find { _1["method_name"] == "at" && _1.dig("start", "line") == 2 }
      arg = inner.fetch("arguments").first
      previous = arg.fetch("type")
      arg["type"] = "untyped"
      refute_equal "::Array[::Time]", read.call.fetch("known")
      arg["type"] = previous
      file.fetch("calls") << original
      assert_equal base, read.call

      path = File.join(root, "probe.rb")
      source = File.read(path)
      %w[Other Range].each do |owner|
        File.write(path, source + "class #{owner}\n  def each = yield('s')\nend\n")
        project.reread
        expected = owner == "Range" ? base.fetch("known") : "::Array[::Time]"
        assert_equal expected, read.call.fetch("known"), owner
      end
    end
  ensure
    ENV[key] = old
  end
end
