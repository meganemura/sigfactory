# frozen_string_literal: true

require "minitest/autorun"
require_relative "job_updates"

class JobUpdatesTest < Minitest::Test
  Probe = VerifiedChanges::JobUpdates

  def trace(src, edges)
    method = Prism.parse("def f; #{src}; end").value.statements.body.first
    Probe.associations(method, method.body.body.last.receiver, edges)
  end

  def test_indirect_diagnostics_cannot_confirm_owner
    src = "x = @owner.posts.find(1); x.notes.new"
    edges = %w[posts notes].map { |name| { name:, kind: :has_many, reason: "unsupported options" } }
    assert_equal %i[unsupported_options unsupported_options], trace(src, edges)
    assert_equal %i[missing missing], trace(src, [])
    assert_equal %i[unconfirmed_owner unconfirmed_owner], trace(src, edges.map { _1.except(:reason) })
    assert_equal :unknown, trace("x = nil; #{src}", edges)
    assert_equal :unknown, trace(src.sub("find", "fetch"), edges)
  end
end
