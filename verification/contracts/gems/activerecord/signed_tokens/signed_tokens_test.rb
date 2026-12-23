# frozen_string_literal: true

# What the contract gives the gem: the two texts a record signs, each a
# String behind the gate on the verifiers. It puts nothing on the
# pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "signed_tokens"

class SignedTokensTest < Minitest::Test
  include Contracts::ContractCase

  GIVES = Contracts::SignedTokens.gives.to_h { [_1.fetch(:method), _1] }.freeze

  def test_the_gem_gets_a_string_for_each
    assert_equal({
      "ActiveRecord::SignedId#signed_id" => "(?expires_in: untyped, ?expires_at: untyped, ?purpose: untyped) -> ::String",
      "ActiveRecord::TokenFor#generate_token_for" => "(untyped purpose) -> ::String"
    }, GIVES.transform_values { _1.fetch(:type) })
  end

  # Another verifier can give any value.
  def test_each_stands_on_the_verifiers_of_the_app
    assert(GIVES.each_value.all? { _1.fetch(:expands) == "plain_verifiers" && _1.fetch(:closed) })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("signed_tokens", text: "class ::Parcel\nend\n", sources: {}, seen: { classes: Contracts::SignedTokens::SEEN })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
