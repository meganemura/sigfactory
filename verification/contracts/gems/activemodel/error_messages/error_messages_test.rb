# frozen_string_literal: true

# Refuse any failed message observation. The booted CLI tests exercise the
# independent withdrawal rules in the shipped contract.
require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "error_messages"

class ErrorMessagesContractTest < Minitest::Test
  include Contracts::ContractCase

  def test_each_observation_is_required
    paths = %w[active_model/errors]
    sources = paths.to_h { |path| ["lib/#{path}.rb", { gem: "activemodel-0.0.0", sha256: "a" * 64 }] }
    seen = { empty: true, duplicate: true, heterogeneous: true }
    text, = written("error_messages", sources: sources, seen: seen)
    assert_equal "", text
    seen.each_key do |key|
      assert_raises(RuntimeError) { written("error_messages", sources: sources, seen: seen.merge(key => false)) }
    end
  end
end
