# frozen_string_literal: true

# Refuse any failed string observation. The booted CLI tests exercise the
# independent withdrawal rules in the shipped contract.
require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "parameterize"

class ParameterizeContractTest < Minitest::Test
  include Contracts::ContractCase

  def test_each_observation_is_required
    paths = %w[active_support/core_ext/string/inflections active_support/inflector/transliterate]
    sources = paths.to_h { |path| ["lib/#{path}.rb", { gem: "activesupport-0.0.0", sha256: "a" * 64 }] }
    seen = { ascii: true, unicode: true, keywords: true }
    text, = written("parameterize", sources: sources, seen: seen)
    assert_equal "", text
    seen.each_key do |key|
      assert_raises(RuntimeError) { written("parameterize", sources: sources, seen: seen.merge(key => false)) }
    end
  end
end
