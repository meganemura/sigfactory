# frozen_string_literal: true

# The contract of the two objects Active Record hands to code that builds
# SQL itself: a class's arel_table and a relation's arel. README.md beside
# this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; arel_builders_conformance.rb calls
# them on the bundle's own Active Record.

require_relative "../../../contract"

module Contracts
  class ArelBuilders < Contract
    about "A class's arel_table is an Arel::Table and a relation's arel an Arel::SelectManager."

    stands_on "activerecord",
      "lib/active_record/core.rb" => [
        "ActiveRecord::Core::ClassMethods#arel_table: @arel_table ||= Arel::Table.new(table_name, klass: self)",
        "ActiveRecord::Core::ClassMethods#inherited: @arel_table = nil"
      ],
      "lib/active_record/model_schema.rb" => [
        "ActiveRecord::ModelSchema::ClassMethods#table_name=: @arel_table        = nil",
        "ActiveRecord::ModelSchema::ClassMethods#reload_schema_from_cache: @arel_table = nil"
      ],
      "lib/active_record/relation.rb" => ["ActiveRecord::Relation#reset: @to_sql = @arel = @loaded = @should_eager_load = nil"],
      "lib/active_record/relation/query_methods.rb" => [
        "ActiveRecord::QueryMethods#arel: @arel ||= build_arel(aliases)",
        "ActiveRecord::QueryMethods#build_arel: arel = Arel::SelectManager.new(table)"
      ]
    at_run_time "the variables of a class and of a relation", assumed: "nothing writes @arel_table of a class or @arel of a relation through a name built at run time"
    observed_by "arel_builders_conformance"

    gives "ActiveRecord::Core::ClassMethods#arel_table", "() -> ::Arel::Table", keeps: "@arel_table",
      by: ["ActiveRecord::Core::ClassMethods#arel_table", "ActiveRecord::Core::ClassMethods#inherited",
           "ActiveRecord::ModelSchema::ClassMethods#table_name=", "ActiveRecord::ModelSchema::ClassMethods#reload_schema_from_cache"]
    gives "ActiveRecord::QueryMethods#arel", "(?untyped) -> ::Arel::SelectManager", keeps: "@arel",
      by: ["ActiveRecord::QueryMethods#arel", "ActiveRecord::QueryMethods#build_arel", "ActiveRecord::Relation#reset"]

    # What each reader gave twice, before and after the write that clears
    # its variable: the class of the object, and whether it was a new one.
    SEEN = { rows: {
      "arel_table" => ["Arel::Table", "Arel::Table", true], "subclass" => ["Arel::Table", "Arel::Table", true],
      "arel" => ["Arel::SelectManager", "Arel::SelectManager", true], "collection" => ["Arel::SelectManager", "Arel::SelectManager", true]
    } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean runs a read, a clear, and a read on its model of a kept value.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("rows")
      made = { "arel_table" => "Arel::Table", "subclass" => "Arel::Table", "arel" => "Arel::SelectManager", "collection" => "Arel::SelectManager" }
      rows = seen.map { |name, (first, second, again)| lean.tuple(lean.string(made.fetch(name)), lean.tuple(lean.string(first), lean.string(second), again ? "true" : "false")) }
      lean.decide "agrees", lean.list(rows), about: "Each reader gave an object of its class before and after its variable was cleared, and a new one after."
    end

    def self.examples(_probe, _report) = nil
  end
end
