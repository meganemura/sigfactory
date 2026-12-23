# frozen_string_literal: true

# Lean holds the result each shipped type of destroy_all and destroy_by
# writes to the list the model of the bodies gives. Each change below
# names another result, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "relation_destroys"

class RelationDestroysCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::RelationDestroys

  def certify = certified("relation_destroys", report: {}, signatures: "")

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
    [["%{model}::ActiveRecord_Relation#destroy_all", "-> ::Array[::%{model}]", "-> ::%{model}"],
     ["%{model}::<<self#destroy_by", "-> ::Array[::%{model}]", "-> ::Array[::%{model}]?"]].each do |method, from, to|
      taken, printed = with_shipped(method, from, to) { certify }
      refute taken, method
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
