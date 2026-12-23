# frozen_string_literal: true

# Lean holds each shipped type to the String the model of the verifier gives.
# Each change below names another result, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "signed_tokens"

class SignedTokensCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::SignedTokens

  def certify = certified("signed_tokens", report: {}, signatures: "")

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
    [["ActiveRecord::SignedId#signed_id", "-> ::String", "-> ::String?"],
     ["ActiveRecord::TokenFor#generate_token_for", "-> ::String", "-> ::Integer"],
     ["%{model}::<<self#find_by_token_for", "-> ::%{model}?", "-> ::%{model}"]].each do |method, from, to|
      taken, printed = with_shipped(method, from, to) { certify }
      refute taken, method
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
