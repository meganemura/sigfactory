# frozen_string_literal: true

# What the contract gives the gem: each query method on the relation, the
# association relation, the collection, and the model's own object, with
# the class of relation it gives there. It puts nothing on the pipeline's
# sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "relation_spawns"

class RelationSpawnsTest < Minitest::Test
  include Contracts::ContractCase

  QUERIES = %w[limit offset distinct readonly lock strict_loading reverse_order references having unscope except only annotate excluding without with with_recursive].freeze
  OWN = "::%{model}::ActiveRecord_Relation"
  ASSOCIATED = "::%{model}::ActiveRecord_AssociationRelation"

  def given = Contracts::RelationSpawns.gives.to_h { [_1.fetch(:method), _1] }

  def results = given.transform_values { _1.fetch(:type).split(" | [T] ").first.split(") -> ", 2).last }

  def test_a_relation_keeps_its_class
    (QUERIES + %w[load reload]).each do |name|
      assert_includes [OWN, "void } -> #{OWN}"], results.fetch("%{model}::ActiveRecord_Relation##{name}")
      assert_includes [ASSOCIATED, "void } -> #{ASSOCIATED}"], results.fetch("%{model}::ActiveRecord_AssociationRelation##{name}")
    end
  end

  def test_a_collection_gives_an_association_relation
    QUERIES.each { assert_equal ASSOCIATED, results.fetch("%{model}::ActiveRecord_Associations_CollectionProxy##{_1}") }
    refute given.key?("%{model}::ActiveRecord_Associations_CollectionProxy#load"), "a collection's load gives the collection"
  end

  # The scope open on a model may be a query through a collection.
  def test_the_model_gives_either_class
    either = "(#{OWN} | #{ASSOCIATED})"
    (QUERIES - %w[reverse_order with] + %w[all]).each { assert_equal either, results.fetch("%{model}::<<self##{_1}") }
    assert_equal "() -> #{OWN} | [T] () { () -> T } -> T", given.fetch("%{model}::<<self#unscoped").fetch(:type)
    %w[reverse_order with].each { refute given.key?("%{model}::<<self##{_1}"), "Active Record's Querying does not list it" }
  end

  def test_what_may_group_or_replace_a_method_has_no_type
    refute(given.keys.any? { _1.match?(/#(group|regroup|extending)\z/) })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("relation_spawns", text: "class ::Parcel\nend\n", sources: {}, seen: {})
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
