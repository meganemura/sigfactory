# frozen_string_literal: true

# Lean holds the results the gem ships for each read on each receiver to
# the kinds the model gives. Each change below gives one read a result of
# another kind, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "relation_reads"

class RelationReadsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::RelationReads

  def certify = certified("relation_reads", report: {}, signatures: "")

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
    [["%{model}::ActiveRecord_Relation#to_a", "-> ::Array[::%{model}]", "-> ::Integer"],
     ["%{model}::ActiveRecord_Associations_CollectionProxy#empty?", "-> bool", "-> ::Integer"],
     ["%{model}::ActiveRecord_AssociationRelation#size", "-> ::Integer", "-> ::Hash[untyped,::Integer]"]].each do |method, from, to|
      taken, printed = with_shipped(method, from, to) { certify }
      refute taken, method
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
