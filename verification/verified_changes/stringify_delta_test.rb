# frozen_string_literal: true

require "minitest/autorun"
require_relative "stringify_delta"

class StringifyDeltaTest < Minitest::Test
  Probe = VerifiedChanges::StringifyDelta

  def check_expr(expr, kind: :text, required: false)
    source = Probe.new("class T; def f = #{expr}; end")
    _, node = source.expression(:f)
    Probe.candidate({ kind:, required: }, node)
  end

  def test_domain
    assert_equal :nil_witness, check_expr("title.to_s")
    assert_equal :preserved, check_expr("self.title.to_s", kind: :string, required: true)
    assert_nil check_expr("title.to_s", kind: :boolean)
    assert_nil check_expr("title.to_s", required: nil)
    %w[title&.to_s title.to_s(1) title.to_str title.strip.to_s].each { assert_nil check_expr(_1) }
    Probe.verify(%i[nil_witness preserved])
  end
end
