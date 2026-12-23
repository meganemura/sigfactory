# frozen_string_literal: true

# What the row count contract gives the gem: update_all on a model's
# relation, collection, relation of a collection, and own object, and
# delete_all on its two relations and own object, give an Integer, filled with the models whose adapter
# is SQLite3's; it puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "row_counts"

class RowCountsTest < Minitest::Test
  include Contracts::ContractCase

  def test_the_gem_gets_the_counts_for_each_model_on_sqlite
    given = Contracts::RowCounts.gives
    assert_equal ["%{model}::ActiveRecord_Relation#update_all", "%{model}::ActiveRecord_Associations_CollectionProxy#update_all", "%{model}::ActiveRecord_AssociationRelation#update_all",
                  "%{model}::ActiveRecord_AssociationRelation#delete_all", "%{model}::<<self#update_all", "%{model}::ActiveRecord_Relation#delete_all", "%{model}::<<self#delete_all"], given.map { _1.fetch(:method) }
    assert(given.all? { _1.fetch(:expands) == "sqlite_models" })
    assert(given.all? { _1.fetch(:type) == (_1.fetch(:method).end_with?("#update_all") ? "(untyped) -> ::Integer" : "() -> ::Integer") })
    assert(given.all? { _1.fetch(:answered_by) == (_1.fetch(:method).include?("<<self") ? "ActiveRecord::Querying" : "ActiveRecord::Relation") })
    # Each stands on the adapter's own count, so a change of SQLite3's
    # affected_rows withdraws every one of them.
    assert(given.all? { _1.fetch(:by).include?("ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements#affected_rows") })
  end

  # A collection's delete_all gives the records it removed or a count by
  # the association's dependent option, so the gem gives it nothing.
  def test_a_collection_gets_no_delete_all
    refute_includes Contracts::RowCounts.gives.map { _1.fetch(:method) }, "%{model}::ActiveRecord_Associations_CollectionProxy#delete_all"
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("row_counts", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::RowCounts::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
