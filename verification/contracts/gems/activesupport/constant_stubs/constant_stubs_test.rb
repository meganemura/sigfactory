# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "constant_stubs"

class ConstantStubsTest < Minitest::Test
  include Contracts::ContractCase

  def test_shipped_type
    assert_equal [["ActiveSupport::Testing::ConstantStubbing#stub_const", "[A] (untyped, untyped, untyped, ?exists: untyped) ?{ () -> A } -> A"]],
      Contracts::ConstantStubs.gives.map { _1.values_at(:method, :type) }
  end

  def test_no_pipeline_signature
    text, report = written("constant_stubs", sources: {}, seen: { results: Contracts::ConstantStubs::SEEN })
    assert_empty text
    refute report.key?(:unresolved)
  end

  def test_certificate
    assert_certificate("returned old value" => { restore: %w[other same same] },
                       "lost false" => { remove: %w[same same other] },
                       "missing case" => { remove: %w[same same] }) do |**changed|
      rows = Contracts::ConstantStubs::SEEN.merge(changed.transform_keys(&:to_s))
      certified("constant_stubs", report: { "observations" => { "results" => rows } }, signatures: "")
    end
  end
end
