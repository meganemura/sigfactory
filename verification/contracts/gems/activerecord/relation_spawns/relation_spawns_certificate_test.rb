# frozen_string_literal: true

# Lean holds the class the gem ships for each method on each receiver to
# the ones the model gives. Each change below takes a class from a type or
# names another, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "relation_spawns"

class RelationSpawnsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::RelationSpawns

  def certify = certified("relation_spawns", report: {}, signatures: "")

  def with_shipped(method, from, to)
    shipped = CONTRACT.gives.map { _1.fetch(:method) == method ? _1.merge(type: _1.fetch(:type).sub(from, to)) : _1 }
    original = CONTRACT.method(:gives)
    CONTRACT.define_singleton_method(:gives) { |*args, **options| args.empty? && options.empty? ? shipped : original.(*args, **options) }
    yield
  ensure
    CONTRACT.singleton_class.send(:remove_method, :gives)
  end

  def test_lean_holds_the_shipped_types_to_the_model
    assert_equal [true, ""], certify
  end

  def test_each_changed_type_is_refused
    own, associated = CONTRACT::OWN, CONTRACT::ASSOCIATED
    [["%{model}::<<self#limit", CONTRACT::EITHER, own],
     ["%{model}::ActiveRecord_Associations_CollectionProxy#distinct", associated, own],
     ["%{model}::ActiveRecord_AssociationRelation#offset", associated, own],
     ["%{model}::ActiveRecord_Relation#lock", own, "::Integer"]].each do |method, from, to|
      taken, printed = with_shipped(method, from, to) { certify }
      refute taken, method
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
