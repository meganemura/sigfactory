# frozen_string_literal: true

# Lean takes a run in which each call gave the value of its block, and
# refuses each other one.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "query_cache_blocks"

class QueryCacheBlocksCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::QueryCacheBlocks::SEEN

  def test_lean_takes_the_values_and_refuses_each_change
    assert_certificate("another value than the block's" => ["uncached", "a value"], "another value with no connection" => ["cache", "with no connection"]) do |method = nil, call = nil|
      given = method ? SEEN.merge(method => SEEN.fetch(method).merge(call => "other")) : SEEN
      certified("query_cache_blocks", report: { "observations" => { "given" => given } }, signatures: "")
    end
  end
end
