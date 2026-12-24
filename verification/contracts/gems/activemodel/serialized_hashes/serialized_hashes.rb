# frozen_string_literal: true

# The contract of a record as a Hash: as_json and serializable_hash give a
# Hash that code may change. README.md beside this file says what it stands
# on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; serialized_hashes_conformance.rb runs
# the methods on models of its own.

require_relative "../../../contract"

module Contracts
  class SerializedHashes < Contract
    about "as_json and serializable_hash of a model give a Hash."

    # A model answers serializable_hash with the first of these, and Active
    # Record's hands on what the next one gives.
    CHAIN = %w[ActiveRecord::Serialization ActiveModel::Serialization].map { "#{_1}#serializable_hash" }.freeze

    stands_on "activemodel",
      "lib/active_model/serialization.rb" => [
        "ActiveModel::Serialization#serializable_hash: return serializable_attributes(attribute_names) if options.blank?",
        "ActiveModel::Serialization#serializable_hash: hash = serializable_attributes(attribute_names)",
        "ActiveModel::Serialization#serializable_hash: hash",
        "ActiveModel::Serialization#serializable_attributes: attribute_names.index_with { |n| read_attribute_for_serialization(n) }"
      ],
      "lib/active_model/serializers/json.rb" => [
        "ActiveModel::Serializers::JSON#as_json: hash = serializable_hash(options).as_json",
        "ActiveModel::Serializers::JSON#as_json: { root => hash }",
        "ActiveModel::Serializers::JSON#as_json: hash"
      ]
    stands_on "activesupport",
      "lib/active_support/core_ext/enumerable.rb" => [["Enumerable#index_with: result = {}", "Enumerable#index_with: to_h { |elem| [elem, yield(elem)] } # rubocop:disable Rails/IndexWith"]],
      "lib/active_support/core_ext/object/json.rb" => ["Hash#as_json: result = {}", "Hash#as_json: result"]
    # An application may have Active Model alone.
    stands_on "activerecord", { "lib/active_record/serialization.rb" => ["ActiveRecord::Serialization#serializable_hash: super(options)"] }, where_loaded: true
    at_run_time "the module that answers super",
      guarded: "each serializable_hash stands on the ones behind it, and a definition of another gem that answers ahead of one of them takes the type from that one, " \
        "and so from every one that hands on what it gives, as_json included"
    at_run_time "what each attribute, method, and association gives", free: "it is a value of the Hash, which stays untyped"
    observed_by "serialized_hashes_conformance"

    # The keys are Strings when the Hash is made. Code puts Symbols beside
    # them (`super.merge(size: 1)`, `hash[:size] = 1`), which a type of
    # String keys would refuse.
    TYPE = "(?untyped) -> ::Hash[untyped, untyped]"
    MADE = ["ActiveModel::Serialization#serializable_attributes", "Enumerable#index_with"].freeze
    CHAIN.each_with_index do |name, at|
      gives name, TYPE, by: [*CHAIN.drop(at), *MADE], calls: MADE
    end
    gives "ActiveModel::Serializers::JSON#as_json", TYPE, by: ["ActiveModel::Serializers::JSON#as_json", *CHAIN, *MADE, "Hash#as_json"], calls: [*CHAIN, *MADE, "Hash#as_json"]

    # The class that each call of the conformance gave.
    SEEN = %w[attributes only methods include root json json_only json_root handed_on].to_h { [_1, "Hash"] }.freeze

    def self.write(page)
      page.observed(gave: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("gave")
      lean.decide "agrees", lean.list(SEEN.keys.map { |call| lean.string(seen.fetch(call)) }), about: "Each call gave a Hash."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Desk\n  def as_json: #{TYPE}\nend\n")
      probe.accepts "desk.as_json(only: [:label]).merge(size: 1)", desk: "::Desk", as: "::Hash[untyped, untyped]"
      probe.accepts "desk.as_json[:size] = 1", desk: "::Desk", as: "untyped"
      probe.refuses "desk.as_json", desk: "::Desk", as: "::String"
    end
  end
end
