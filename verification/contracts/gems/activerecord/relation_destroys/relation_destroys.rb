# frozen_string_literal: true

# The contract of destroy_all and destroy_by on a model's relation, on its
# association relation, and on the model's own object: each runs destroy on
# the records the relation loads and gives them as an Array.
# README.md beside this file says what it stands on.
#
# A collection is left out: its destroy_all asks its association, by
# another body.
#
# It gives the types to the gem alone.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; relation_destroys_conformance.rb runs
# the methods on the bundle's own Active Record.

require_relative "../../../contract"

module Contracts
  class RelationDestroys < Contract
    about "destroy_all and destroy_by on a model's relation, association relation, and own object give the Array of the records they loaded, whether each was destroyed or not."
    after "relation_reads"

    RELATION = "ActiveRecord::Relation"

    stands_on "activerecord",
      "lib/active_record/relation.rb" => [
        "ActiveRecord::Relation#destroy_all: records.each(&:destroy).tap { reset }",
        "ActiveRecord::Relation#destroy_by: where(*args).destroy_all",
        "ActiveRecord::Relation#records: @records",
        "ActiveRecord::Relation#load: @records = exec_queries(&block)",
        "ActiveRecord::Relation#exec_queries: records = instantiate_records(rows, &block)",
        "ActiveRecord::Relation#instantiate_records: model._load_from_sql(rows, &block).freeze"
      ],
      "lib/active_record/association_relation.rb" => ["ActiveRecord::AssociationRelation#exec_queries: super do |record|"],
      "lib/active_record/relation/query_methods.rb" => [
        ["ActiveRecord::QueryMethods#where: spawn.where!(*args)", "ActiveRecord::QueryMethods#where: spawn._where!(args.shift, args)"]
      ],
      "lib/active_record/relation/spawn_methods.rb" => ["ActiveRecord::SpawnMethods#spawn: already_in_scope?(model.scope_registry) ? model.all : clone"],
      "lib/active_record/scoping/named.rb" => ["ActiveRecord::Scoping::Named::ClassMethods#all: default_scoped(all_queries: all_queries)"]
    stands_on "activerecord", "lib/active_record/querying.rb" => []
    stands_on "activesupport",
      "lib/active_support/core_ext/module/delegation.rb" => ["Module#delegate: def delegate(*methods, to: nil, prefix: nil, allow_nil: nil, private: nil)"],
      "lib/active_support/delegation.rb" => ["ActiveSupport::Delegation::<<self#generate: owner.module_eval(method_def.join(\";\"), file, line)"]
    at_run_time "the rows the relation finds", free: "none gives an empty Array, and each loaded record is of the model's class"
    at_run_time "what destroy gives for each record", free: "each gives the list it walks, so a destroy that a callback halts changes nothing of the result"
    at_run_time "the scope open on the model", free: "a relation or an association relation, whose records are of the model's class either way"
    observed_by "relation_destroys_conformance"

    TYPES = { "destroy_all" => "()", "destroy_by" => "(?)" }.freeze
    # destroy_by hands its arguments to where, so the gem writes the
    # overloads that name the model's columns.
    REGISTRY = { "destroy_by" => "destroy_by" }.freeze
    RECORDS = ["#{RELATION}#records", "#{RELATION}#load", "#{RELATION}#exec_queries", "#{RELATION}#instantiate_records"].freeze
    BY = { "destroy_all" => ["#{RELATION}#destroy_all", *RECORDS],
           "destroy_by" => ["#{RELATION}#destroy_by", "#{RELATION}#destroy_all", "ActiveRecord::QueryMethods#where", "ActiveRecord::SpawnMethods#spawn", *RECORDS] }.freeze
    ASSOCIATED = "ActiveRecord::AssociationRelation#exec_queries"

    TYPES.each do |name, takes|
      type = "#{takes} -> ::Array[::%{model}]"
      gives "%{model}::ActiveRecord_Relation##{name}", type, by: BY.fetch(name), expands: "models", answered_by: RELATION, registry: REGISTRY[name]
      gives "%{model}::ActiveRecord_AssociationRelation##{name}", type, by: [*BY.fetch(name), ASSOCIATED], expands: "models", answered_by: RELATION, registry: REGISTRY[name]
      gives "%{model}::<<self##{name}", type, defined_by: "delegate(*QUERYING_METHODS, to: :all)", shape: "(*untyped, **untyped)",
        by: ["Module#delegate", "ActiveSupport::Delegation::<<self#generate", "ActiveRecord::Scoping::Named::ClassMethods#all", *BY.fetch(name), ASSOCIATED],
        expands: "models", answered_by: "ActiveRecord::Querying", registry: REGISTRY[name]
    end

    def self.write(page)
      page.observed
      nil
    end

    # RelationDestroys.lean holds each shipped result to the one the bodies
    # give. The contract writes no signature of its own, so the types are
    # read from `gives`.
    def self.certify(lean, _report, _signatures)
      rows = gives.map do |given|
        lean.tuple(lean.string(given.fetch(:method).delete_prefix("%{model}::")),
          given.fetch(:type).end_with?(" -> ::Array[::%{model}]") ? ".records" : ".other")
      end
      lean.decide "agrees", lean.list(rows), about: "destroy_all and destroy_by give the list of the model's records on each receiver."
    end

    def self.examples(_probe, _report) = nil
  end
end
