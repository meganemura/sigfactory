# frozen_string_literal: true

require "minitest/autorun"
require_relative "check_nil_association"

class CheckNilAssociationTest < Minitest::Test
  C = CheckNilAssociation
  ROOT = File.join(__dir__, "codetriage")

  def trace
    JSON.load_file(File.expand_path("../../docs/research/2026-12/20-nil-association.json", __dir__))
  end

  def test_syntax
    text = "class Issue; belongs_to :repo; def repo_name; repo.name; end; end"
    assert_equal "name", C.expression(text).fetch(:outer)
    ["repo&.name", "repo.name(1)", "repo.try(:name)", "repo.name rescue nil", "@repo.name"].each do |other|
      assert_raises(RuntimeError) { C.expression(text.sub("repo.name", other)) }
    end
    assert_raises(RuntimeError) { C.expression(text.sub("belongs_to", "has_one")) }
  end

  def test_lean_only_uses_precall_data
    fresh = trace["observed"]["before"]
    assigned = trace["control"]["before"]
    site = { outer: "name", safe: false }
    C.check_lean(C.proof(site, fresh, assigned))
    [C.proof(site.merge(safe: true), fresh, assigned),
     C.proof(site, assigned, assigned),
     C.proof(site, fresh.merge("key" => 1), assigned),
     C.proof(site, fresh.merge("defined_on_nil" => true), assigned.merge("defined_on_nil" => true)),
     C.proof(site, fresh.merge("fallback" => "Custom"), assigned.merge("fallback" => "Custom"))].each do |proof|
      error = assert_raises(RuntimeError) { C.check_lean(proof) }
      assert_includes error.message, "Check.lean"
    end
    assert_raises(RuntimeError) { C.state(assigned.merge("stale" => true)) }
  end

  def test_pinned_replay
    skip "CodeTriage submodule unavailable" unless File.file?(File.join(ROOT, C::FILE))
    assert_equal "verified", C.verify(ROOT, trace)[:status]
    [->(t) { t["app"][C::FILE] = "changed" },
     ->(t) { t["implementation"].clear },
     ->(t) { t["observed"]["events"].reverse! },
     ->(t) { t["observed"]["outcome"]["nil_receiver"] = false },
     ->(t) { t["observed"]["outcome"]["name"] = "repo" },
     ->(t) { t["observed"]["outcome"]["line"] += 1 },
     ->(t) { t["control"]["before"]["assigned"] = false },
     ->(t) { t["control"]["outcome"]["returned"] = nil }].each do |edit|
      data = trace
      edit.call(data)
      assert_raises(RuntimeError) { C.verify(ROOT, data) }
    end
  end
end
