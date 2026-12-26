# frozen_string_literal: true

# The contract of the texts a record signs, and of the record a token
# finds: signed_id and generate_token_for give a String, what the verifier
# of the record's class makes of the id or the payload, and
# find_by_token_for gives a record of the model or nil. README.md beside
# this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; signed_tokens_conformance.rb signs
# records on the bundle's own Active Record.

require_relative "../../../contract"

module Contracts
  class SignedTokens < Contract
    about "signed_id and generate_token_for on a record give a String, the one Active Support's own MessageVerifier makes, where every model class signs with one, " \
      "and find_by_token_for gives a record of the model or nil."
    after "record_finders"

    stands_on "activerecord",
      "lib/active_record/signed_id.rb" => [
        "ActiveRecord::SignedId#signed_id: self.class.signed_id_verifier.generate id, expires_in: expires_in, expires_at: expires_at, purpose: self.class.combine_signed_id_purposes(purpose)",
        ["ActiveRecord::SignedId::ClassMethods#signed_id_verifier: return _signed_id_verifier if _signed_id_verifier",
         "ActiveRecord::SignedId::ClassMethods#signed_id_verifier: ActiveSupport::MessageVerifier.new secret, digest: \"SHA256\", serializer: JSON, url_safe: true"]
      ],
      "lib/active_record/token_for.rb" => [
        "ActiveRecord::TokenFor#generate_token_for: self.class.token_definitions.fetch(purpose).generate_token(self)",
        "ActiveRecord::TokenFor#generate_token: message_verifier.generate(payload_for(model), expires_in: expires_in, purpose: full_purpose)",
        "ActiveRecord::TokenFor#message_verifier: defining_class.generated_token_verifier",
        "ActiveRecord::TokenFor::ClassMethods#find_by_token_for: all.find_by_token_for(purpose, token)",
        ["ActiveRecord::TokenFor::RelationMethods#find_by_token_for: model.token_definitions.fetch(purpose).resolve_token(token) { |id| find_by(model.primary_key => [id]) }",
         "ActiveRecord::TokenFor::RelationMethods#find_by_token_for: model.token_definitions.fetch(purpose).resolve_token(token) { |id| find_by(model.primary_key => id) }"],
        "ActiveRecord::TokenFor#resolve_token: model = yield(payload[0]) if payload",
        "ActiveRecord::TokenFor#resolve_token: model if model && payload_for(model) == payload"
      ],
      "lib/active_record/relation/finder_methods.rb" => [
        "ActiveRecord::FinderMethods#find_by: where(arg, *args).take",
        "ActiveRecord::FinderMethods#take: limit ? find_take_with_limit(limit) : find_take",
        "ActiveRecord::FinderMethods#find_take: @take ||= limit(1).records.first"
      ],
      "lib/active_record/associations/collection_proxy.rb" => ["ActiveRecord::Associations::CollectionProxy#take: super"],
      "lib/active_record/scoping/named.rb" => ["ActiveRecord::Scoping::Named::ClassMethods#all: default_scoped(all_queries: all_queries)"]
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
    at_run_time "the tokens a model class declared",
      guarded: "the booted app says whether each is an object of Active Record's own TokenDefinition with no method of its own, and whether a text of the app names " \
        "token_definitions or that class (the plain_verifiers and token_models gates); where not, the methods keep the skeleton's type"
    at_run_time "the encoders of Base64", guarded: "the booted app says whether Base64 answers both with the defs of its gem (the plain_verifiers gate), and a definition of either name " \
      "in a text of the app takes the types away"
    at_run_time "the row a token's id finds", free: "find_by gives one record of the model, or nil where the text holds no id or no row has it"
    at_run_time "the serializer and the digest of the verifier", free: "Base64 makes a String of whatever the serializer gives, or raises, and a digest is added to that String"
    at_run_time "the id and the payload", free: "they are signed inside the String; a new record has none, and signed_id raises for it"
    at_run_time "the purposes a class declared", free: "generate_token_for raises for one it did not"
    observed_by "signed_tokens_conformance"
    assumes "no gem gives a model class another verifier or another definition of a token after the app booted, and none replaces an encoder of Base64 then"

    SIGN = ["ActiveSupport::MessageVerifier#generate", "ActiveSupport::MessageVerifier#create_message", "ActiveSupport::MessageVerifier#sign_encoded",
      "ActiveSupport::Messages::Codec#encode"].freeze
    # Global ID's verifier, a class below, encodes for itself, by Base64 too.
    GLOBAL = "GlobalID::Verifier#encode"
    # What the last of them calls on the text it was handed.
    CORE = ["String#<<"].freeze
    # What encode calls on Base64, whose methods nothing of Rails owns.
    ENCODERS = %w[strict_encode64 urlsafe_encode64].freeze

    gives "ActiveRecord::SignedId#signed_id", "(?expires_in: untyped, ?expires_at: untyped, ?purpose: untyped) -> ::String",
      by: ["ActiveRecord::SignedId#signed_id", "ActiveRecord::SignedId::ClassMethods#signed_id_verifier", *SIGN, GLOBAL], calls: SIGN, core: CORE, kept_names: ENCODERS, closed: true,
      expands: "plain_verifiers"
    gives "ActiveRecord::TokenFor#generate_token_for", "(untyped purpose) -> ::String",
      by: ["ActiveRecord::TokenFor#generate_token_for", "ActiveRecord::TokenFor#generate_token", "ActiveRecord::TokenFor#message_verifier", *SIGN, GLOBAL], calls: SIGN, core: CORE, kept_names: ENCODERS,
      closed: true, expands: "plain_verifiers"

    # find_by_token_for runs the find_by of the relation it is asked of, and
    # gives back what that gives, or nil. Its form ending in ! runs find,
    # which a collection answers by another body, and is left out.
    FINDER = "ActiveRecord::TokenFor::RelationMethods"
    FINDS = ["#{FINDER}#find_by_token_for", "ActiveRecord::TokenFor#resolve_token", "ActiveRecord::FinderMethods#find_by", "ActiveRecord::FinderMethods#take",
      "ActiveRecord::FinderMethods#find_take", "ActiveRecord::Associations::CollectionProxy#take"].freeze
    FOUND = "(untyped purpose, untyped token) -> ::%{model}?"
    %w[ActiveRecord_Relation ActiveRecord_AssociationRelation ActiveRecord_Associations_CollectionProxy].each do |receiver|
      gives "%{model}::#{receiver}#find_by_token_for", FOUND, by: FINDS, calls: ["ActiveRecord::FinderMethods#find_by"], expands: "token_models", answered_by: FINDER
    end
    gives "%{model}::<<self#find_by_token_for", FOUND, by: ["ActiveRecord::TokenFor::ClassMethods#find_by_token_for", "ActiveRecord::Scoping::Named::ClassMethods#all", *FINDS],
      expands: "token_models", answered_by: "ActiveRecord::TokenFor::ClassMethods"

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
        result = given.fetch(:type)[/-> (.+)\z/, 1]
        lean.tuple(lean.string(given.fetch(:method).delete_prefix("%{model}::")), { "::String" => ".text", "::%{model}?" => ".found" }.fetch(result, ".other"))
      end
      lean.decide "agrees", lean.list(rows), about: "signed_id and generate_token_for give the String the verifier makes, and find_by_token_for a record or nil."
    end

    def self.examples(_probe, _report) = nil
  end
end
