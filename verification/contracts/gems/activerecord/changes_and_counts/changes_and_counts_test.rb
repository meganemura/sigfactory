# frozen_string_literal: true

# What the contract gives the gem: a Hash for each list of changes and an
# Integer for a count in SQL. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "changes_and_counts"

class ChangesAndCountsTest < Minitest::Test
  include Contracts::ContractCase

  def test_the_gem_gets_a_hash_and_an_integer
    assert_equal({ "ActiveModel::Dirty#changes" => "() -> ::Hash[untyped, untyped]", "ActiveModel::Dirty#previous_changes" => "() -> ::Hash[untyped, untyped]",
                   "ActiveRecord::AttributeMethods::Dirty#saved_changes" => "() -> ::Hash[untyped, untyped]", "ActiveRecord::Querying#count_by_sql" => "(untyped sql) -> ::Integer" },
      Contracts::ChangesAndCounts.gives.to_h { [_1.fetch(:method), _1.fetch(:type)] })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("changes_and_counts", text: "class ::Parcel\nend\n", sources: {}, seen: { classes: Contracts::ChangesAndCounts::SEEN })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
