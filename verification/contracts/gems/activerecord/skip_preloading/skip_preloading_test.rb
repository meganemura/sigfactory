# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "skip_preloading"

class SkipPreloadingTest < Minitest::Test
  include Contracts::ContractCase

  def test_query_method
    assert_equal [["ActiveRecord::QueryMethods#skip_preloading!", "() ?{ (untyped) -> untyped } -> self"]],
      Contracts::SkipPreloading.gives.map { _1.values_at(:method, :type) }
  end

  def test_no_pipeline_signature
    text, report = written("skip_preloading", sources: {}, seen: { results: Contracts::SkipPreloading::SEEN })
    assert_empty text
    refute report.key?(:unresolved)
  end

  def test_certificate
    assert_certificate("changed return" => { results: %w[self self other delegated] },
                       "collection also returns itself" => { results: %w[self self self self] }) do |results: Contracts::SkipPreloading::SEEN|
      certified("skip_preloading", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end
end
