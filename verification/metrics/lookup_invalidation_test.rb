# frozen_string_literal: true

require "minitest/autorun"
require_relative "lookup_invalidation"

class LookupInvalidationTest < Minitest::Test
  Probe = LookupInvalidation
  NAMES = %i[compact_blank reject join].freeze

  def test_refusals
    {
      "def join = 7" => :definition,
      "def a.join = 7" => :definition,
      "Array.send(:define_method, :join) { 7 }" => :reflective,
      "Array.__send__('prepend', M)" => :reflective,
      "a.public_send(selector)" => :computed,
      "using Custom" => :lexical,
      "include M" => :ancestors,
      "alias join other" => :alias_or_undef,
      "def (" => :parse
    }.each do |source, why|
      assert_includes Probe.reasons(source, NAMES), why
      assert_nil Probe.key({ "a" => source }, NAMES, "boot")
    end
  end

  def test_revision_and_source
    text = +"[1].join"
    files = { "a" => text }
    old = Probe.key(files, NAMES, "one")
    assert Probe.reuse?(old, Probe.key(files, NAMES, "one"))
    refute Probe.reuse?(old, Probe.key(files, NAMES, "two"))
    refute Probe.reuse?(old, Probe.key(files, [:join], "one"))
    refute Probe.reuse?(old, Probe.key(files, NAMES, nil))
    refute Probe.reuse?(nil, old)
    refute Probe.reuse?(nil, nil)
    text.replace("[2].join")
    refute Probe.reuse?(old, Probe.key(files, NAMES, "one"))
    files["b"] = "using M"
    assert_nil Probe.key(files, NAMES, "one")
  end
end
