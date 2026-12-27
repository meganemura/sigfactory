# frozen_string_literal: true

# The contract of the reads app code asks a relation for most: its
# records as an Array (to_a, records), how many there are (count, size,
# length), and whether there are any (empty?, any?, none?, one?, many?),
# on a model's relation, its association relation, and its collection,
# and count, any?, none?, one?, and many? on the model's own object.
# README.md beside this file says what it stands on.
#
# count and size give a Hash on a grouped relation. `group` gives no type,
# so a relation the signatures name is one that nothing groups, but for a
# default scope or an association's scope, which the booted app reads, and
# for code that groups in place or runs a class method in the scope of a
# grouped relation, which the checked files show. Where one may group, the
# gem leaves count and size untyped.
#
# It gives the types to the gem alone, for the classes Active Record makes
# for each model and for the model's own object.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; relation_reads_conformance.rb runs the
# reads on the bundle's own Active Record.

require_relative "../../../contract"

module Contracts
  class RelationReads < Contract
    about "to_a and records of a model's relation, association relation, and collection give an Array of the model's records; count, size, and length an Integer; empty?, any?, none?, one?, and many? true or false; and count, any?, none?, one?, and many? the same on the model."
    after "record_finders"

    stands_on "activerecord",
      "lib/active_record/relation.rb" => [
        "ActiveRecord::Relation#to_ary: records.dup",
        "ActiveRecord::Relation#records: @records",
        "ActiveRecord::Relation#load: @records = exec_queries(&block)",
        "ActiveRecord::Relation#exec_queries: records = instantiate_records(rows, &block)",
        ["ActiveRecord::Relation#instantiate_records: model._load_from_sql(rows, &block).freeze",
         "ActiveRecord::Relation#instantiate_records: klass._load_from_sql(rows, &block).freeze"],
        "ActiveRecord::Relation#size: records.length",
        "ActiveRecord::Relation#size: count(:all)",
        "ActiveRecord::Relation#empty?: records.empty?",
        "ActiveRecord::Relation#empty?: !exists?",
        "ActiveRecord::Relation#any?: !empty?",
        "ActiveRecord::Relation#any?: return super if args.present? || block_given?",
        "ActiveRecord::Relation#none?: empty?",
        "ActiveRecord::Relation#none?: return super if args.present? || block_given?",
        "ActiveRecord::Relation#one?: return records.one? if loaded?",
        "ActiveRecord::Relation#one?: limited_count == 1",
        "ActiveRecord::Relation#many?: return records.many? if loaded?",
        "ActiveRecord::Relation#many?: limited_count > 1",
        "ActiveRecord::Relation#limited_count: limit_value ? count : limit(2).count"
      ],
      "lib/active_record/relation/finder_methods.rb" => [
        "ActiveRecord::FinderMethods#exists?: skip_query_cache_if_necessary do"
      ],
      "lib/active_record/relation/calculations.rb" => [
        "ActiveRecord::Calculations#count: super()",
        "ActiveRecord::Calculations#count: calculate(:count, column_name)",
        "ActiveRecord::Calculations#calculate: result = group_values.any? ? Hash.new : 0",
        "ActiveRecord::Calculations#perform_calculation: execute_simple_calculation(operation, column_name, distinct)",
        "ActiveRecord::Calculations#execute_simple_calculation: type_cast_calculated_value(result.cast_values.first, operation, type)",
        "ActiveRecord::Calculations#type_cast_calculated_value: value.to_i"
      ],
      "lib/active_record/relation/delegation.rb" => [],
      "lib/active_record/association_relation.rb" => ["ActiveRecord::AssociationRelation#exec_queries: super do |record|"],
      "lib/active_record/associations/collection_proxy.rb" => [
        "ActiveRecord::Associations::CollectionProxy#records: load_target",
        "ActiveRecord::Associations::CollectionProxy#load_target: @association.load_target",
        "ActiveRecord::Associations::CollectionProxy#size: @association.size",
        "ActiveRecord::Associations::CollectionProxy#empty?: @association.empty?",
        "ActiveRecord::Associations::CollectionProxy#calculate: null_scope? ? scope.calculate(operation, column_name) : super"
      ],
      "lib/active_record/associations/collection_association.rb" => [
        "ActiveRecord::Associations::CollectionAssociation#load_target: @target = merge_target_lists(find_target, target)",
        "ActiveRecord::Associations::CollectionAssociation#size: target.size",
        "ActiveRecord::Associations::CollectionAssociation#size: unsaved_records.size + count_records",
        "ActiveRecord::Associations::CollectionAssociation#empty?: size.zero?",
        "ActiveRecord::Associations::CollectionAssociation#empty?: target.empty? && !scope.exists?"
      ],
      "lib/active_record/associations/has_many_association.rb" => [
        "ActiveRecord::Associations::HasManyAssociation#count_records: owner.read_attribute(reflection.counter_cache_column).to_i",
        "ActiveRecord::Associations::HasManyAssociation#count_records: [association_scope.limit_value, count].compact.min"
      ],
      "lib/active_record/scoping/named.rb" => ["ActiveRecord::Scoping::Named::ClassMethods#all: default_scoped(all_queries: all_queries)"]
    # The delegate line of a model's own object is held by its digest in
    # the gem's file, not by a marker: a marker in a class body holds no
    # body.
    stands_on "activerecord", "lib/active_record/querying.rb" => []
    stands_on "activesupport",
      "lib/active_support/core_ext/module/delegation.rb" => ["Module#delegate: def delegate(*methods, to: nil, prefix: nil, allow_nil: nil, private: nil)"],
      "lib/active_support/delegation.rb" => ["ActiveSupport::Delegation::<<self#generate: owner.module_eval(method_def.join(\";\"), file, line)"],
      "lib/active_support/core_ext/enumerable.rb" => ["Enumerable#many?: any? { (cnt += 1) > 1 }"]
    at_run_time "loaded?, @none, and @association_ids", free: "each branch gives an Array, a count, or a truth value of the same class, whichever is read"
    at_run_time "the groups of the relation",
      guarded: "group gives no type, and the gem leaves count and size untyped where a default scope or an association's scope may group, or where a checked file groups a relation in place, calls scoping, or calls a class method on what group gives"
    at_run_time "the rows a query loads", free: "the types name only the model's class, which each loaded record is an instance of"
    at_run_time "the count the database gives", free: "type_cast_calculated_value sends it to_i, which gives an Integer on no row too"
    observed_by "relation_reads_conformance"
    assumes "no code runs these inside the scoping of a grouped relation that the checked text does not show: a scoping call, or a class method called on what group gives",
      "the limit a relation holds is the Integer that limit makes of its argument"

    RECORDS = "() -> ::Array[::%{model}]"
    COUNT = "() { (::%{model}) -> untyped } -> ::Integer | (?untyped column_name) -> ::Integer"
    INTEGER = "() -> ::Integer"
    BOOL = "() -> bool"
    # With an argument each compares the records with it, and with a block
    # each runs it on the records.
    ASK = "() -> bool | () { (::%{model}) -> untyped } -> bool | (untyped pattern) -> bool"
    MANY = "() -> bool | () { (::%{model}) -> untyped } -> bool"

    SHAPE = "(*untyped, **untyped)"
    DELEGATE = ["Module#delegate", "ActiveSupport::Delegation::<<self#generate"].freeze
    LENGTH = <<~RUBY.strip
      delegate :to_xml, :encode_with, :length, :each, :join, :intersect?,
                   :[], :&, :|, :+, :-, :sample, :reverse, :rotate, :compact, :in_groups, :in_groups_of,
                   :to_sentence, :to_fs, :to_formatted_s, :as_json,
                   :shuffle, :split, :slice, :index, :rindex, to: :records
    RUBY

    RELATION = "ActiveRecord::Relation"
    PROXY = "ActiveRecord::Associations::CollectionProxy"
    COLLECTION = "ActiveRecord::Associations::CollectionAssociation"
    # What gives the records of each class.
    LOAD = %w[records load exec_queries instantiate_records].map { "#{RELATION}##{_1}" }.freeze
    LOADED = {
      "ActiveRecord_Relation" => LOAD,
      "ActiveRecord_AssociationRelation" => [*LOAD, "ActiveRecord::AssociationRelation#exec_queries"].freeze,
      "ActiveRecord_Associations_CollectionProxy" => ["#{PROXY}#records", "#{PROXY}#load_target", "#{COLLECTION}#load_target"].freeze
    }.freeze
    COUNTED = %w[count calculate perform_calculation execute_simple_calculation type_cast_calculated_value].map { "ActiveRecord::Calculations##{_1}" }.freeze
    EMPTY = ["#{RELATION}#empty?", "ActiveRecord::FinderMethods#exists?"].freeze
    LIMITED = ["#{RELATION}#limited_count", *COUNTED].freeze
    ASKS = {
      "any?" => ["#{RELATION}#any?", *EMPTY], "none?" => ["#{RELATION}#none?", *EMPTY],
      "one?" => ["#{RELATION}#one?", *LIMITED], "many?" => ["#{RELATION}#many?", "Enumerable#many?", *LIMITED]
    }.freeze
    # A collection counts and looks through its association.
    PROXY_SIZE = ["#{PROXY}#size", "#{COLLECTION}#size", "ActiveRecord::Associations::HasManyAssociation#count_records", "#{PROXY}#calculate", *COUNTED].freeze
    PROXY_EMPTY = ["#{PROXY}#empty?", "#{COLLECTION}#empty?", "ActiveRecord::FinderMethods#exists?", *PROXY_SIZE].freeze

    LOADED.each do |made, loaded|
      proxy = made.end_with?("CollectionProxy")
      owner = "%{model}::#{made}"
      gives "#{owner}#to_a", RECORDS, defined_by: "alias to_a to_ary", shape: "()", by: ["#{RELATION}#to_ary", *loaded], expands: "models", answered_by: RELATION, core: proxy ? ["Array#dup"] : []
      gives "#{owner}#to_ary", RECORDS, by: ["#{RELATION}#to_ary", *loaded], expands: "models", answered_by: RELATION, core: proxy ? ["Array#dup"] : []
      gives "#{owner}#records", RECORDS, by: loaded, expands: "models", answered_by: proxy ? PROXY : RELATION
      gives "#{owner}#length", INTEGER, defined_by: LENGTH, shape: SHAPE, by: [*DELEGATE, *loaded], expands: "models", answered_by: "ActiveRecord::Delegation"
      gives "#{owner}#count", COUNT, by: [*COUNTED, *("#{PROXY}#calculate" if proxy)], expands: "models", answered_by: "ActiveRecord::Calculations"
      gives "#{owner}#size", INTEGER, by: proxy ? PROXY_SIZE : ["#{RELATION}#size", *loaded, *COUNTED], expands: "models", answered_by: proxy ? PROXY : RELATION
      gives "#{owner}#empty?", BOOL, by: proxy ? PROXY_EMPTY : EMPTY, expands: "models", answered_by: proxy ? PROXY : RELATION
      ASKS.each do |method, by|
        gives "#{owner}##{method}", method == "many?" ? MANY : ASK, by: proxy ? [*by, *PROXY_EMPTY].uniq : by, expands: "models", answered_by: RELATION
      end
    end
    # The model's own object hands the call to `all`, a relation of the
    # model, with the delegate line of Querying.
    { "count" => [COUNT, COUNTED], **ASKS.to_h { |method, by| [method, [method == "many?" ? MANY : ASK, by]] } }.each do |method, (type, by)|
      gives "%{model}::<<self##{method}", type, defined_by: "delegate(*QUERYING_METHODS, to: :all)", shape: SHAPE,
        by: [*DELEGATE, "ActiveRecord::Scoping::Named::ClassMethods#all", *by], expands: "models", answered_by: "ActiveRecord::Querying"
    end

    # What each read gives is compared where the conformance runs it.
    def self.write(page)
      page.observed
      nil
    end

    # RelationReads.lean holds the results the gem ships, for each read on
    # each receiver, to the kinds the model gives. The contract writes no
    # signature of its own, so the types are read from `gives`.
    def self.certify(lean, _report, _signatures)
      kind = { "::Array[::%{model}]" => ".records", "::Integer" => ".count", "bool" => ".truth" }
      rows = gives.map do |given|
        results = given.fetch(:type).split(" | ").map { kind.fetch(_1[/-> (\S+)\z/, 1].to_s, ".other") }
        raise "#{given.fetch(:method)} gives two kinds of result" unless results.uniq.one?

        lean.tuple(".#{given.fetch(:method)[/#(.+)\z/, 1].delete("?")}", results.first)
      end
      lean.decide "agrees", lean.list(rows), about: "Each read's shipped result is the kind the model gives it."
    end

    def self.examples(_probe, _report) = nil
  end
end
