# frozen_string_literal: true

require "minitest/autorun"
require_relative "rest_receivers"

class RestReceiversTest < Minitest::Test
  Probe = VerifiedChanges::RestReceivers
  SRC = <<~RUBY
    class Dispatch
      def invoke(*items)
        items.each do |item|
          publish(item)
          [false].each { |other| publish(item) }
        end
      end
      def publish(x)
        record(value: x.label)
      end
    end
  RUBY

  def trace(src)
    root = Prism.parse(src)
    assert root.success?
    GeneratedConstructors.walk(root.value) do |node, parents|
      next unless node.is_a?(Prism::CallNode) && node.name == :label
      return Probe.trace(parents.grep(Prism::DefNode).last, node, parents).map(&:last)
    end
    flunk
  end

  def test_capture_agrees_with_ruby
    depths = trace(SRC)
    assert_equal [0, 1], depths
    Probe.verify_depths(depths)
    scope = Module.new
    scope.module_eval(SRC)
    instance = scope.const_get(:Dispatch).new
    seen = []
    instance.define_singleton_method(:record) { |value:| seen << value }
    item = Struct.new(:label)
    instance.invoke(item.new(1), item.new(2))
    assert_equal [1, 1, 2, 2], seen
  end

  def test_invalidation
    assert_empty trace(SRC.sub("record(", "x = nil; record("))
    assert_empty trace(SRC.sub("items.each", "items = []; items.each"))
    assert_empty trace(SRC.sub("|item|", "|item| item ||= nil;"))
    assert_equal [0], trace(SRC.sub("|other|", "|item|"))
    assert_empty trace(SRC.sub("items.each", "items.map"))
    assert_empty trace(SRC.sub("publish(x)", "publish(x = nil)"))
  end
end
