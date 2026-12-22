# frozen_string_literal: true

# Refuse any failed predicate observation. The booted CLI tests exercise the
# independent withdrawal rules in the shipped contract.
require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "environment_reader"

class EnvironmentReaderContractTest < Minitest::Test
  include Contracts::ContractCase

  def test_each_observation_is_required
    paths = %w[rails active_support/string_inquirer]
    sources = paths.to_h { |path| ["lib/#{path}.rb", { gem: path == "rails" ? "railties-0.0.0" : "activesupport-0.0.0", sha256: "a" * 64 }] }
    seen = { stock: true, custom: true, negative: true }
    text, = written("environment_reader", sources: sources, seen: seen)
    assert_equal "", text
    seen.each_key do |key|
      assert_raises(RuntimeError) { written("environment_reader", sources: sources, seen: seen.merge(key => false)) }
    end
  end
end
