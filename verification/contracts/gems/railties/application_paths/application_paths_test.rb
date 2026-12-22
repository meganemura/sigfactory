# frozen_string_literal: true

# Refuse any failed path observation. The booted CLI tests exercise the
# independent withdrawal rules in the shipped contract.
require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "application_paths"

class ApplicationPathsContractTest < Minitest::Test
  include Contracts::ContractCase

  def test_each_observation_is_required
    paths = %w[rails rails/application rails/engine rails/engine/configuration]
    sources = paths.to_h { |path| ["lib/#{path}.rb", { gem: "railties-0.0.0", sha256: "a" * 64 }] }
    seen = { root: true, public_path: true, normalized: true }
    text, = written("application_paths", sources: sources, seen: seen)
    assert_equal "", text
    seen.each_key do |key|
      assert_raises(RuntimeError) { written("application_paths", sources: sources, seen: seen.merge(key => false)) }
    end
  end
end
