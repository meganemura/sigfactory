# frozen_string_literal: true

require "minitest/autorun"
require_relative "join_probe"
require_relative "join_returns"

class JoinReturnsTest < Minitest::Test
  def trace(receiver, &block)
    JoinProbe.observe(File.expand_path(__FILE__), block.source_location.last, receiver, &block)
  end

  def check(kind, sample, edits = {}, signature: JoinReturns.declaration(kind))
    _, _, target, type, = JoinReturns::CONTRACTS.fetch(kind)
    site = { "kind" => "typed", "name" => "join", "receiver_type" => type,
             "reached" => [target], "keywords" => {}, "spread" => nil }
    JoinReturns.check(kind, [site.merge(edits)], sample, signature)
  end

  def test_both_core_targets
    file = trace(File) { File.join("a", "b") }
    array = trace(Array) { ["a", "b"].join("/") }
    assert_nil check(:file, file)
    assert_nil check(:array, array)
    assert_equal "dispatch", check(:file, file, { "reached" => ["::Other.join"] })
    assert_equal "dispatch", check(:array, array, { "kind" => "untyped" })
    assert_equal "core_declaration", check(:file, file, signature: "(*path) -> Integer")
    assert_equal "arguments", check(:file, file, { "spread" => "*" })
  end

  def test_replacement_returning_a_string_does_not_count
    replacement = Class.new do
      def self.join(*) = "looks fine"
    end
    result = trace(File) { replacement.join("a") }
    assert result.fetch("string")
    assert_equal "no_native_return", check(:file, result)
    array = ["a"]
    def array.join(*) = "also fine"
    assert_equal "no_native_return", check(:array, trace(Array) { array.join("/") })
  end

  def test_argument_failure_is_not_a_native_return
    result = trace(File) { File.join(unknown_path) }
    assert_equal "unknown_path", result.fetch("missing")
    assert_empty result.fetch("events")
    assert_equal "no_native_return", check(:file, result)
  end
end
