# frozen_string_literal: true

# The contract of the query methods that give a relation whatever they
# are given, and take no name of a column that a type could check: limit,
# offset, distinct, readonly, lock, strict_loading, reverse_order,
# references, having, unscope, except, only, annotate, excluding, and
# without, with and with_recursive, with load and reload, on a model's relation, its association
# relation, and its collection, and those the model's own object hands on,
# with all and unscoped.
# README.md beside this file says what it stands on.
#
# Each works on a copy of its receiver (spawn), so it gives a relation of
# the receiver's class. A collection hands the call to its scope, an
# association relation. The model's own object starts from `all`, which is
# a relation of the model, or a copy of the association relation whose
# scoping is open.
#
# group is left out: a type would name a relation that nothing groups.
# extending is left out: what it is given may replace any method.
#
# It gives the types to the gem alone.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; relation_spawns_conformance.rb runs the
# methods on the bundle's own Active Record.

require_relative "../../../contract"

module Contracts
  class RelationSpawns < Contract
    about "limit, offset, distinct, readonly, lock, strict_loading, reverse_order, references, having, unscope, except, only, annotate, excluding, without, with, and with_recursive give a relation of the receiver's class, and on a collection an association relation; all and unscoped give the model's relation."
    after "relation_reads"

    QUERY = "ActiveRecord::QueryMethods"
    SPAWN = "ActiveRecord::SpawnMethods"
    RELATION = "ActiveRecord::Relation"
    PROXY = "ActiveRecord::Associations::CollectionProxy"
    # Each method that spawns and hands its arguments to the method of its
    # name that ends in !, which gives self, with the parameters it takes.
    SPAWNS = {
      "limit" => "untyped value", "offset" => "untyped value", "distinct" => "?untyped value", "readonly" => "?untyped value", "lock" => "?untyped locks",
      "strict_loading" => "?untyped value", "reverse_order" => "", "references" => "*untyped table_names", "having" => "untyped opts, *untyped rest",
      "unscope" => "*untyped args", "annotate" => "*untyped args", "excluding" => "*untyped records",
      "with" => "*untyped args", "with_recursive" => "*untyped args"
    }.freeze
    # Each that spawns and gives the copy other values.
    VALUES = { "except" => "*untyped skips", "only" => "*untyped onlies" }.freeze

    stands_on "activerecord",
      "lib/active_record/relation/query_methods.rb" => [
        "ActiveRecord::QueryMethods#limit: spawn.limit!(value)",
        "ActiveRecord::QueryMethods#limit!: self.limit_value = value",
        "ActiveRecord::QueryMethods#offset: spawn.offset!(value)",
        "ActiveRecord::QueryMethods#offset!: self.offset_value = value",
        "ActiveRecord::QueryMethods#distinct: spawn.distinct!(value)",
        "ActiveRecord::QueryMethods#distinct!: self.distinct_value = value",
        "ActiveRecord::QueryMethods#readonly: spawn.readonly!(value)",
        "ActiveRecord::QueryMethods#readonly!: self.readonly_value = value",
        "ActiveRecord::QueryMethods#lock: spawn.lock!(locks)",
        "ActiveRecord::QueryMethods#lock!: self.lock_value = locks || true",
        "ActiveRecord::QueryMethods#strict_loading: spawn.strict_loading!(value)",
        "ActiveRecord::QueryMethods#strict_loading!: self.strict_loading_value = value",
        "ActiveRecord::QueryMethods#reverse_order: spawn.reverse_order!",
        "ActiveRecord::QueryMethods#reverse_order!: self.order_values = reverse_sql_order(orders)",
        "ActiveRecord::QueryMethods#references: spawn.references!(*table_names)",
        "ActiveRecord::QueryMethods#references!: self.references_values |= table_names",
        "ActiveRecord::QueryMethods#having: opts.blank? ? self : spawn.having!(opts, *rest)",
        "ActiveRecord::QueryMethods#having!: self.having_clause += build_having_clause(opts, rest)",
        "ActiveRecord::QueryMethods#unscope: spawn.unscope!(*args)",
        ["ActiveRecord::QueryMethods#unscope!: self.unscope_values |= args",
         "ActiveRecord::QueryMethods#unscope!: self.unscope_values += args"],
        "ActiveRecord::QueryMethods#annotate: spawn.annotate!(*args)",
        ["ActiveRecord::QueryMethods#annotate!: self.annotate_values |= args",
         "ActiveRecord::QueryMethods#annotate!: self.annotate_values += args"],
        "ActiveRecord::QueryMethods#excluding: spawn.excluding!(records + relations.flat_map(&:ids))",
        ["ActiveRecord::QueryMethods#excluding!: self.where_clause += build_where_clause(primary_key => ids).invert",
         "ActiveRecord::QueryMethods#excluding!: self.where_clause += Relation::WhereClause.new(predicates)"],
        [["ActiveRecord::QueryMethods#with: spawn.with!(*args)", "ActiveRecord::QueryMethods#with!: self.with_values |= args",
          "ActiveRecord::QueryMethods#with_recursive: spawn.with_recursive!(*args)", "ActiveRecord::QueryMethods#with_recursive!: self.with_values |= args"],
          ["ActiveRecord::QueryMethods#with: spawn.with!(*args)", "ActiveRecord::QueryMethods#with!: self.with_values += args",
           "ActiveRecord::QueryMethods#with_recursive: spawn.with_recursive!(*args)", "ActiveRecord::QueryMethods#with_recursive!: self.with_values += args"],
          ["ActiveRecord::QueryMethods#with: spawn._with!(process_with_args(args))", "ActiveRecord::QueryMethods#with!: def with!(*args) = _with!(process_with_args(args)) # :nodoc:",
            "ActiveRecord::QueryMethods#with_recursive!: def with_recursive!(*args) = _with_recursive!(process_with_args(args)) # :nodoc:",
            "ActiveRecord::QueryMethods#with_recursive: spawn._with_recursive!(process_with_args(args))"]]
      ],
      "lib/active_record/relation/spawn_methods.rb" => [
        ["ActiveRecord::SpawnMethods#spawn: already_in_scope?(model.scope_registry) ? model.all : clone",
         "ActiveRecord::SpawnMethods#spawn: already_in_scope?(klass.scope_registry) ? klass.all : clone"],
        "ActiveRecord::SpawnMethods#except: relation_with values.except(*skips)",
        "ActiveRecord::SpawnMethods#only: relation_with values.slice(*onlies)",
        "ActiveRecord::SpawnMethods#relation_with: result.instance_variable_set(:@values, values)"
      ],
      "lib/active_record/relation.rb" => [
        "ActiveRecord::Relation#load: @records = exec_queries(&block)",
        "ActiveRecord::Relation#reload: reset",
        "ActiveRecord::Relation#reload: load"
      ],
      "lib/active_record/associations/collection_proxy.rb" => ["ActiveRecord::Associations::CollectionProxy#scope: @scope ||= @association.scope"],
      "lib/active_record/associations/collection_association.rb" => ["ActiveRecord::Associations::CollectionAssociation#scope: scope.none! if null_scope?"],
      "lib/active_record/associations/association.rb" => [
        "ActiveRecord::Associations::Association#scope: target_scope.merge!(association_scope)",
        "ActiveRecord::Associations::Association#target_scope: AssociationRelation.create(klass, self).merge!(klass.scope_for_association)"
      ],
      "lib/active_record/associations/through_association.rb" => ["ActiveRecord::Associations::ThroughAssociation#target_scope: scope.merge!("],
      "lib/active_record/scoping/named.rb" => [
        "ActiveRecord::Scoping::Named::ClassMethods#all: default_scoped(all_queries: all_queries)",
        "ActiveRecord::Scoping::Named::ClassMethods#default_scoped: build_default_scope(scope, all_queries: all_queries) || scope"
      ],
      "lib/active_record/scoping/default.rb" => ["ActiveRecord::Scoping::Default::ClassMethods#unscoped: block_given? ? relation.scoping(&block) : relation"],
      "lib/active_record/core.rb" => ["ActiveRecord::Core::ClassMethods#relation: relation = Relation.create(self)"]
    # Rails 8.2 hands six of them their arguments as one Array, through a
    # method of the name with an underscore, which no earlier lock has.
    stands_on "activerecord", {
      "lib/active_record/relation/query_methods.rb" => [
        "ActiveRecord::QueryMethods#_annotate!: self.annotate_values |= args",
        "ActiveRecord::QueryMethods#_having!: self.having_clause += build_having_clause(opts, rest)",
        "ActiveRecord::QueryMethods#_references!: self.references_values |= table_names unless table_names.empty?",
        "ActiveRecord::QueryMethods#_unscope!: self.unscope_values |= args",
        "ActiveRecord::QueryMethods#_with!: self.with_values |= args",
        "ActiveRecord::QueryMethods#_with_recursive!: self.with_values |= args"
      ]
    }, part: :underscored
    stands_on "activerecord", "lib/active_record/querying.rb" => []
    stands_on "activesupport",
      "lib/active_support/core_ext/module/delegation.rb" => ["Module#delegate: def delegate(*methods, to: nil, prefix: nil, allow_nil: nil, private: nil)"],
      "lib/active_support/delegation.rb" => ["ActiveSupport::Delegation::<<self#generate: owner.module_eval(method_def.join(\";\"), file, line)"]
    at_run_time "the scope open on the model when spawn, all, or an association's scope runs",
      free: "the scoping of a relation or an association relation of the model, or none, and the class's type names both"
    at_run_time "the arguments", free: "each sets a value of the copy or raises; none changes what is returned"
    at_run_time "what a default scope gives",
      guarded: "the booted app leaves the class's and the relations' types away where a default scope is not shown to give a plain relation"
    at_run_time "disable_joins of the association", guarded: "the gem leaves a type that names the relation's class away where an association with disable_joins holds the model"
    observed_by "relation_spawns_conformance"

    OWN = "::%{model}::ActiveRecord_Relation"
    ASSOCIATED = "::%{model}::ActiveRecord_AssociationRelation"
    EITHER = "(#{OWN} | #{ASSOCIATED})".freeze
    COLLECTION = "::%{model}::ActiveRecord_Associations_CollectionProxy"

    SHAPE = "(*untyped, **untyped)"
    DELEGATE = ["Module#delegate", "ActiveSupport::Delegation::<<self#generate"].freeze
    # What an association relation of a collection is made by.
    SCOPE = ["#{PROXY}#scope", "ActiveRecord::Associations::CollectionAssociation#scope", "ActiveRecord::Associations::Association#scope",
             "ActiveRecord::Associations::Association#target_scope", "ActiveRecord::Associations::ThroughAssociation#target_scope"].freeze
    ALL = ["ActiveRecord::Scoping::Named::ClassMethods#all", "ActiveRecord::Scoping::Named::ClassMethods#default_scoped", "ActiveRecord::Core::ClassMethods#relation"].freeze

    # The ones Rails 8.2 hands on through a method with an underscore.
    UNDERSCORED = %w[annotate having references unscope with with_recursive].freeze

    METHODS = {
      **SPAWNS.to_h { |name, takes| [name, [takes, QUERY, ["#{QUERY}##{name}", "#{QUERY}##{name}!", *("#{QUERY}#_#{name}!" if UNDERSCORED.include?(name)), "#{SPAWN}#spawn"]]] },
      **VALUES.to_h { |name, takes| [name, [takes, SPAWN, ["#{SPAWN}##{name}", "#{SPAWN}#relation_with", "#{SPAWN}#spawn"]]] }
    }.freeze

    { "ActiveRecord_Relation" => OWN, "ActiveRecord_AssociationRelation" => ASSOCIATED }.each do |made, result|
      METHODS.each do |name, (takes, module_name, by)|
        gives "%{model}::#{made}##{name}", "(#{takes}) -> #{result}", by: by, expands: "models", answered_by: module_name
      end
      gives "%{model}::#{made}#without", "(*untyped records) -> #{result}", defined_by: "alias :without :excluding", shape: "(*untyped records)",
        by: METHODS.fetch("excluding").last, expands: "models", answered_by: QUERY
      gives "%{model}::#{made}#load", "() ?{ (::%{model}) -> void } -> #{result}", by: ["#{RELATION}#load"], expands: "models", answered_by: RELATION
      gives "%{model}::#{made}#reload", "() -> #{result}", by: ["#{RELATION}#reload", "#{RELATION}#load"], expands: "models", answered_by: RELATION
    end
    # The collection hands each on to its scope with one delegate line, and
    # without with it.
    [*METHODS, ["without", METHODS.fetch("excluding").then { |takes, module_name, by| [takes, module_name, by] }]].each do |name, (takes, _, by)|
      gives "#{COLLECTION.delete_prefix("::")}##{name}", "(#{takes}) -> #{ASSOCIATED}", defined_by: "delegate(*delegate_methods, to: :scope)", shape: SHAPE,
        by: [*DELEGATE, *SCOPE, *by], expands: "models", answered_by: PROXY
      # Querying's list holds neither reverse_order nor with.
      next if %w[reverse_order with].include?(name)

      gives "%{model}::<<self##{name}", "(#{takes}) -> #{EITHER}", defined_by: "delegate(*QUERYING_METHODS, to: :all)", shape: SHAPE,
        by: [*DELEGATE, *ALL, *by], expands: "models", answered_by: "ActiveRecord::Querying"
    end
    gives "%{model}::<<self#all", "() -> #{EITHER}", by: ALL, expands: "models", answered_by: "ActiveRecord::Scoping::Named::ClassMethods"
    gives "%{model}::<<self#unscoped", "() -> #{OWN} | [T] () { () -> T } -> T",
      by: ["ActiveRecord::Scoping::Default::ClassMethods#unscoped", "ActiveRecord::Core::ClassMethods#relation"], expands: "models", answered_by: "ActiveRecord::Scoping::Default::ClassMethods"

    # What each method gives is compared where the conformance runs it.
    def self.write(page)
      page.observed
      nil
    end

    RECEIVERS = { "ActiveRecord_Relation" => ".relation", "ActiveRecord_AssociationRelation" => ".associated", "ActiveRecord_Associations_CollectionProxy" => ".collection", "<<self" => ".model" }.freeze

    # RelationSpawns.lean holds the classes the gem ships, for each method
    # on each receiver, to the ones the model gives. The contract writes no
    # signature of its own, so the types are read from `gives`. What
    # unscoped gives with a block is the block's own value, in no relation.
    def self.certify(lean, _report, _signatures)
      rows = gives.map do |given|
        owner, name = given.fetch(:method).split("#", 2)
        results = given.fetch(:type).split(" | [T] ").first.rpartition("-> ").last.delete("()").split(" | ")
        kinds = results.map { { OWN => ".relation", ASSOCIATED => ".associated" }.fetch(_1, ".other") }
        lean.tuple(RECEIVERS.fetch(owner.split("::", 2).last), name == "unscoped" ? ".unscoped" : ".spawn", lean.list(kinds))
      end
      lean.decide "agrees", lean.list(rows), about: "Each method's shipped result names every class the model gives it."
    end

    def self.examples(_probe, _report) = nil
  end
end
