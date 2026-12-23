# frozen_string_literal: true

# What the contract gives the gem: the two texts a record signs, each a
# String, and the record a token finds, each behind a gate. It puts nothing
# on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "signed_tokens"

class SignedTokensTest < Minitest::Test
  include Contracts::ContractCase

  GIVES = Contracts::SignedTokens.gives.to_h { [_1.fetch(:method), _1] }.freeze

  TEXTS = %w[ActiveRecord::SignedId#signed_id ActiveRecord::TokenFor#generate_token_for].freeze

  def test_the_gem_gets_a_string_for_each_text
    assert_equal ["(?expires_in: untyped, ?expires_at: untyped, ?purpose: untyped) -> ::String", "(untyped purpose) -> ::String"],
      TEXTS.map { GIVES.fetch(_1).fetch(:type) }
  end

  # Another verifier can give any value, and so can another encoder.
  def test_each_text_stands_on_the_verifiers_of_the_app
    GIVES.values_at(*TEXTS).each do |given|
      assert_equal ["plain_verifiers", true, %w[strict_encode64 urlsafe_encode64]], given.values_at(:expands, :closed, :kept_names)
    end
  end

  def test_a_token_finds_a_record_or_nil_on_each_receiver
    finders = GIVES.except(*TEXTS)
    assert_equal %w[ActiveRecord_Relation ActiveRecord_AssociationRelation ActiveRecord_Associations_CollectionProxy <<self].map { "%{model}::#{_1}#find_by_token_for" }, finders.keys
    assert(finders.each_value.all? { _1.fetch(:type) == "(untyped purpose, untyped token) -> ::%{model}?" && _1.fetch(:expands) == "token_models" })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("signed_tokens", text: "class ::Parcel\nend\n", sources: {}, seen: { classes: Contracts::SignedTokens::SEEN })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
