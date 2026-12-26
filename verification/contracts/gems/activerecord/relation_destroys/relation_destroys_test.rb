# frozen_string_literal: true

# What the contract gives the gem: destroy_all on a model's relation,
# association relation, and own object, each with an Array of the model's
# records. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "relation_destroys"

class RelationDestroysTest < Minitest::Test
  include Contracts::ContractCase

  def test_each_receiver_gives_the_records
    given = Contracts::RelationDestroys.gives.to_h { [_1.fetch(:method).delete_prefix("%{model}::"), _1] }
    receivers = %w[ActiveRecord_Relation ActiveRecord_AssociationRelation <<self]
    assert_equal receivers.map { "#{_1}#destroy_all" }, given.keys
    given.each do |name, member|
      assert_equal "() -> ::Array[::%{model}]", member.fetch(:type)
      assert_equal name.start_with?("<<self") ? "ActiveRecord::Querying" : "ActiveRecord::Relation", member.fetch(:answered_by)
      assert_equal !name.start_with?("ActiveRecord_Relation"), member.fetch(:by).include?("ActiveRecord::AssociationRelation#exec_queries")
    end
  end

  # A collection's destroy_all is another body, which asks its association.
  def test_a_collection_is_left_out
    refute(Contracts::RelationDestroys.gives.any? { _1.fetch(:method).include?("CollectionProxy") })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("relation_destroys", text: "class ::Parcel\nend\n", sources: {}, seen: {})
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
