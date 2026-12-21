# frozen_string_literal: true

require "minitest/autorun"
require_relative "forwarding_evidence"

class ForwardingEvidenceTest < Minitest::Test
  OLD = "class A; def label = title; end"
  NEW = "class A; def label = helper; def helper = self.title; end"
  BODY = [:A, "def helper = self.title"].freeze

  def compare(chain, edited = NEW)
    VerifiedChanges::ForwardingEvidence.check(
      OLD, edited, :label, { kind: :string, required: false },
      left: { label: [[:A, "def label = title"]] },
      right: { label: [[:A, "def label = helper"]], helper: chain }
    )
  end

  def test_lookup_at_intermediate_method
    assert_equal :conditional, compare([:miss, BODY, nil])[:status]
    [[nil, BODY], [:blocked, BODY], [[:Override, "def helper = nil"], BODY], []].each do |slots|
      assert_equal :unknown, compare(slots)[:status]
    end
  end

  def test_projection_is_invalidated
    ["self.other", "label", "title.strip", "helper", "title || false"].each do |body|
      assert_equal :unknown, compare([BODY], NEW.sub("self.title", body))[:status]
    end
    assert_equal :unknown, compare([BODY], NEW.sub("self.title", "title"))[:status]
  end

  def test_ruby_override_changes_outer_return
    scope = Module.new
    scope.module_eval(NEW)
    klass = scope.const_get(:A)
    klass.define_method(:title) { "x" }
    obj = klass.new
    assert_equal "x", obj.label
    klass.prepend(Module.new { def helper = nil })
    assert_nil obj.label
  end
end
