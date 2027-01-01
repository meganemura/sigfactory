# frozen_string_literal: true

# What the contract gives the gem: the value of the block, which the type
# lets be missing. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "query_cache_blocks"

class QueryCacheBlocksTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SEEN = Contracts::QueryCacheBlocks::SEEN

  def test_the_gem_gets_the_value_of_the_block
    given = Contracts::QueryCacheBlocks.gives.to_h { _1.values_at(:method, :type) }
    assert_equal "[A] (?dirties: untyped) ?{ () -> A } -> A", given.fetch("ActiveRecord::QueryCache::ClassMethods#uncached")
    assert_equal "[A] () ?{ () -> A } -> A", given.fetch("ActiveRecord::QueryCache::ClassMethods#cache")
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("query_cache_blocks", text: BEFORE, sources: {}, seen: { given: SEEN })
    assert_equal BEFORE, text
    refute report.key?(:unresolved)
  end

  def test_another_value_stops_the_run
    other = SEEN.merge("uncached" => SEEN.fetch("uncached").merge("nil" => "other"))
    assert_raises(RuntimeError) { written("query_cache_blocks", text: BEFORE, sources: {}, seen: { given: other }) }
  end
end
