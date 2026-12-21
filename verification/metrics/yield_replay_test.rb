# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "parameter_callers"

# Isolate the effect of one hypothetical block contract. This is a
# checker experiment and makes no claim that the gem inferred the input.
class YieldReplayTest < Minitest::Test
  def setup
    require "scarp"
    skip "scarp has no binary for this platform" unless File.executable?(Scarp.executable)
  rescue LoadError
    skip "scarp is not installed"
  end

  def replay(input, value)
    Dir.mktmpdir do |root|
      %w[sig app].each { Dir.mkdir(File.join(root, _1)) }
      File.write(File.join(root, "Steepfile"), <<~STEEP)
        target :app do
          disable_collection
          signature "sig"
          check "app"
        end
      STEEP
      File.write(File.join(root, "app/relay.rb"), <<~SOURCE)
        class Relay
          def relay
            yield #{value.inspect}
          end
          def read
            relay { |item| item.upcase }
          end
          def wrong
            relay { |item| item.even? }
          end
        end
      SOURCE
      File.write(File.join(root, "sig/relay.rbs"), <<~RBS)
        class Relay
          def relay: () ?{ (#{input}) -> untyped } -> untyped
          def read: () -> untyped
          def wrong: () -> untyped
        end
      RBS
      report = ParameterCallers.calls_of(root, File.join(root, "out"))
      file = report.fetch("files").find { _1["path"] == "app/relay.rb" }
      assert_equal "typed", file.fetch("status")
      [file.fetch("calls").to_h { [_1["method_name"], _1["kind"]] }, file.fetch("diagnostics").map { _1["code"] }]
    end
  end

  def test_checking_the_block_needs_a_valid_producer
    before, diagnostics = replay("?", "text")
    assert_empty diagnostics
    assert_equal %w[untyped untyped], before.values_at("upcase", "even?")

    after, diagnostics = replay("String", "text")
    assert_equal %w[typed no_method], after.values_at("upcase", "even?")
    assert_equal ["Ruby::NoMethod"], diagnostics

    # The consumer still trusts the invalid signature.
    invalid, diagnostics = replay("String", 42)
    assert_equal after, invalid
    assert_includes diagnostics, "Ruby::ArgumentTypeMismatch"
  end
end
