# frozen_string_literal: true

# The contract of the finders of a model with a password: authenticate_by
# and the find_by_<name>_reset_token that has_secure_password makes each
# give a record of the model or nil. README.md beside this file says what
# it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; password_finders_conformance.rb runs
# them.

require_relative "../../../contract"

module Contracts
  class PasswordFinders < Contract
    about "authenticate_by and find_by_<name>_reset_token give a record of the model they were called on, or nil."
    after "signed_tokens"

    stands_on "activerecord",
      "lib/active_record/secure_password.rb" => [
        "ActiveRecord::SecurePassword::ClassMethods#authenticate_by: return if passwords.any? { |name, value| value.nil? || value.empty? }",
        "ActiveRecord::SecurePassword::ClassMethods#authenticate_by: if record = find_by(identifiers)",
        "ActiveRecord::SecurePassword::ClassMethods#authenticate_by: record if passwords.count { |name, value| record.public_send(:\"authenticate_\#{name}\", value) } == passwords.size"
      ],
      "lib/active_record/core.rb" => [
        "ActiveRecord::Core::ClassMethods#find_by: return super if scope_attributes?",
        "ActiveRecord::Core::ClassMethods#find_by: cached_find_by(hash.keys, hash.values)"
      ],
      "lib/active_record/token_for.rb" => [
        "ActiveRecord::TokenFor::ClassMethods#find_by_token_for: all.find_by_token_for(purpose, token)",
        ["ActiveRecord::TokenFor::RelationMethods#find_by_token_for: model.token_definitions.fetch(purpose).resolve_token(token) { |id| find_by(model.primary_key => [id]) }",
         "ActiveRecord::TokenFor::RelationMethods#find_by_token_for: model.token_definitions.fetch(purpose).resolve_token(token) { |id| find_by(model.primary_key => id) }"],
        "ActiveRecord::TokenFor#resolve_token: model if model && payload_for(model) == payload"
      ],
      "lib/active_record/relation/finder_methods.rb" => [
        "ActiveRecord::FinderMethods#find_by: where(arg, *args).take",
        "ActiveRecord::FinderMethods#take: limit ? find_take_with_limit(limit) : find_take",
        "ActiveRecord::FinderMethods#find_take: @take ||= limit(1).records.first"
      ],
      "lib/active_record/scoping/named.rb" => ["ActiveRecord::Scoping::Named::ClassMethods#all: default_scoped(all_queries: all_queries)"],
      # A relation runs a class method of its model within its own scope,
      # and gives what the method gives.
      "lib/active_record/relation.rb" => ["ActiveRecord::Relation#scoping: _scoping(self, registry, all_queries, &block)", "ActiveRecord::Relation#_scoping: yield"],
      "lib/active_record/relation/delegation.rb" => [
        ["ActiveRecord::Delegation::GeneratedRelationMethods#generate_method: scoping { model.\#{method}(...) }",
         "ActiveRecord::Delegation::GeneratedRelationMethods#generate_method: scoping { klass.\#{method}(...) }"],
        ["ActiveRecord::Delegation::ClassSpecificRelation#method_missing: scoping { model.public_send(method, ...) }",
         "ActiveRecord::Delegation::ClassSpecificRelation#method_missing: scoping { @klass.public_send(method, ...) }"]
      ]
    stands_on "activemodel", "lib/active_model/secure_password.rb" => [
      "ActiveModel::SecurePassword::ClassMethods#has_secure_password: def self.find_by_\#{attribute}_reset_token(token)",
      "ActiveModel::SecurePassword::ClassMethods#has_secure_password: find_by_token_for(:\#{attribute}_reset, token)"
    ]
    at_run_time "the methods authenticate_<name> of the record", free: "what they give is counted and dropped: the call gives the record find_by found, or nil"
    at_run_time "the model a password is asked of", guarded: "the booted app says that the model answers authenticate_by with Active Record's def, that it has an attribute whose name ends in _digest, " \
      "and that no relation class answers the name itself (the password_models expansion)"
    at_run_time "the tokens a model class declared",
      guarded: "the booted app says whether each is an object of Active Record's own TokenDefinition, as the signed tokens contract asks (the password_tokens expansion)"
    at_run_time "the row that find_by finds", free: "find_by gives one record of the model, or nil where no row has the values"
    observed_by "password_finders_conformance"

    GENERATOR = "ActiveModel::SecurePassword::ClassMethods#has_secure_password"
    PASSWORD = "ActiveRecord::SecurePassword::ClassMethods"
    # A relation answers a class method of its model through these, and the
    # gem writes a member that stands on them on each relation too.
    FORWARD = %w[
      ActiveRecord::Delegation::ClassSpecificRelation#method_missing ActiveRecord::Delegation::GeneratedRelationMethods#generate_method
      ActiveRecord::Relation#scoping ActiveRecord::Relation#_scoping
    ].freeze
    FIND = ["ActiveRecord::FinderMethods#find_by", "ActiveRecord::FinderMethods#take", "ActiveRecord::FinderMethods#find_take", "ActiveRecord::Scoping::Named::ClassMethods#all"].freeze
    CORE = "ActiveRecord::Core::ClassMethods#find_by"
    TOKEN = "ActiveRecord::TokenFor::ClassMethods#find_by_token_for"
    TOKENS = [TOKEN, "ActiveRecord::TokenFor::RelationMethods#find_by_token_for", "ActiveRecord::TokenFor#resolve_token"].freeze

    gives "%{model}::<<self#authenticate_by", "(untyped attributes) -> ::%{model}?", by: ["#{PASSWORD}#authenticate_by", CORE, *FIND, *FORWARD], calls: [CORE, "ActiveRecord::FinderMethods#find_by"],
      kept_names: "authenticate_by", expands: "password_models", answered_by: PASSWORD
    gives "%{model}::<<self#find_by_%{attribute}_reset_token", "(untyped token) -> ::%{model}?", by: [GENERATOR, *TOKENS, *FIND, *FORWARD], calls: [TOKEN, "ActiveRecord::FinderMethods#find_by"],
      kept_names: "find_by_%{attribute}_reset_token", generator: GENERATOR, expands: "password_tokens", defined_by: 'def self.find_by_#{attribute}_reset_token(token)', shape: "(untyped token)"

    # What each call of the conformance gave: the record, or nil.
    SEEN = { "right" => "record", "wrong" => "nil", "nobody" => "nil", "blank" => "nil", "scoped" => "record", "scoped_out" => "nil", "association" => "record", "proxy" => "record",
             "token" => "record", "token_scoped" => "record", "token_unknown" => "nil" }.freeze
    # The way each of them goes through the model: whether a row is found,
    # and whether it is the one asked for.
    MODEL = { "right" => [true, true], "wrong" => [true, false], "nobody" => [false, true], "blank" => [false, true], "scoped" => [true, true], "scoped_out" => [false, true],
              "association" => [true, true], "proxy" => [true, true], "token" => [true, true], "token_scoped" => [true, true], "token_unknown" => [false, true] }.freeze
    VALUES = { "record" => "(some ())", "nil" => "none" }.freeze

    def self.write(page)
      page.observed(classes: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("classes")
      rows = MODEL.map { |name, (found, same)| lean.tuple(found, same, VALUES.fetch(seen.fetch(name))) }
      lean.decide "agrees", lean.list(rows), about: "Each call gave the record that find_by found where it is the one asked for, and nil else."
    end

    def self.examples(_probe, _report) = nil
  end
end
