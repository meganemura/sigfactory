# frozen_string_literal: true

# The contract of the texts a record signs: signed_id and
# generate_token_for give a String, what the verifier of the record's
# class makes of the id or the payload. README.md beside this file says
# what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; signed_tokens_conformance.rb signs
# records on the bundle's own Active Record.

require_relative "../../../contract"

module Contracts
  class SignedTokens < Contract
    about "signed_id and generate_token_for on a record give a String, the one Active Support's own MessageVerifier makes, where every model class signs with one."
    after "record_finders"

    stands_on "activerecord",
      "lib/active_record/signed_id.rb" => [
        "ActiveRecord::SignedId#signed_id: self.class.signed_id_verifier.generate id, expires_in: expires_in, expires_at: expires_at, purpose: self.class.combine_signed_id_purposes(purpose)",
        "ActiveRecord::SignedId::ClassMethods#signed_id_verifier: return _signed_id_verifier if _signed_id_verifier"
      ],
      "lib/active_record/token_for.rb" => [
        "ActiveRecord::TokenFor#generate_token_for: self.class.token_definitions.fetch(purpose).generate_token(self)",
        "ActiveRecord::TokenFor#generate_token: message_verifier.generate(payload_for(model), expires_in: expires_in, purpose: full_purpose)",
        "ActiveRecord::TokenFor#message_verifier: defining_class.generated_token_verifier"
      ]
    stands_on "activesupport",
      "lib/active_support/message_verifier.rb" => [
        "ActiveSupport::MessageVerifier#generate: create_message(value, **options)",
        "ActiveSupport::MessageVerifier#create_message: sign_encoded(encode(serialize_with_metadata(value, **options)))",
        "ActiveSupport::MessageVerifier#sign_encoded: encoded << SEPARATOR << digest"
      ],
      "lib/active_support/messages/codec.rb" => [
        "ActiveSupport::Messages::Codec#encode: url_safe ? ::Base64.urlsafe_encode64(data, padding: false) : ::Base64.strict_encode64(data)"
      ]
    stands_on "globalid", "lib/global_id/verifier.rb" => ["GlobalID::Verifier#encode: ::Base64.urlsafe_encode64(data)"]
    at_run_time "the verifier a model class signs with",
      guarded: "the booted app says whether signed_id_verifier and generated_token_verifier of every Active Record class are objects of ActiveSupport::MessageVerifier itself " \
        "with no method of their own, and whether a text of the app names a place where another can come in (the plain_verifiers gate); where not, both keep the skeleton's type"
    at_run_time "the serializer and the digest of the verifier", free: "Base64 makes a String of whatever the serializer gives, or raises, and a digest is added to that String"
    at_run_time "the id and the payload", free: "they are signed inside the String; a new record has none, and signed_id raises for it"
    at_run_time "the purposes a class declared", free: "generate_token_for raises for one it did not"
    observed_by "signed_tokens_conformance"
    assumes "no gem gives a model class another verifier after the app booted, and no gem or app replaces Base64"

    SIGN = ["ActiveSupport::MessageVerifier#generate", "ActiveSupport::MessageVerifier#create_message", "ActiveSupport::MessageVerifier#sign_encoded",
      "ActiveSupport::Messages::Codec#encode"].freeze
    # Global ID's verifier, a class below, encodes for itself, by Base64 too.
    GLOBAL = "GlobalID::Verifier#encode"
    # What the last of them calls on the text it was handed.
    CORE = ["String#<<"].freeze

    gives "ActiveRecord::SignedId#signed_id", "(?expires_in: untyped, ?expires_at: untyped, ?purpose: untyped) -> ::String",
      by: ["ActiveRecord::SignedId#signed_id", "ActiveRecord::SignedId::ClassMethods#signed_id_verifier", *SIGN, GLOBAL], calls: SIGN, core: CORE, closed: true,
      expands: "plain_verifiers"
    gives "ActiveRecord::TokenFor#generate_token_for", "(untyped purpose) -> ::String",
      by: ["ActiveRecord::TokenFor#generate_token_for", "ActiveRecord::TokenFor#generate_token", "ActiveRecord::TokenFor#message_verifier", *SIGN, GLOBAL], calls: SIGN, core: CORE,
      closed: true, expands: "plain_verifiers"

    # The class of what each call of the conformance gave.
    SEEN = { "signed_id" => "String", "signed_id_with_purpose" => "String", "signed_id_that_ends" => "String", "generate_token_for" => "String",
             "generate_token_for_with_payload" => "String" }.freeze

    def self.write(page)
      page.observed(classes: SEEN)
      nil
    end

    # Lean holds each shipped type to what the model of the bodies gives.
    def self.certify(lean, _report, _signatures)
      rows = gives.map do |given|
        lean.tuple(lean.string(given.fetch(:method).split("#").last.to_s), given.fetch(:type).end_with?(" -> ::String") ? ".text" : ".other")
      end
      lean.decide "agrees", lean.list(rows), about: "signed_id and generate_token_for give the String the verifier makes."
    end

    def self.examples(_probe, _report) = nil
  end
end
