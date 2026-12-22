# frozen_string_literal: true

# Reads arel_table on a class and its subclass and arel on a relation and
# on an association's collection, clears the variable each keeps the way
# Active Record does, and reads again, on tables of its own in memory.

require_relative "../../../conformance"

# The collection finds its class by name.
module SigfactoryArelBuilders; end

Contracts::Conformance.run("arel_builders", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_built_shelves) { |t| t.string :label }
  check.table(:sigfactory_built_rows) { |t| t.integer :shelf_id }
  row = SigfactoryArelBuilders.const_set(:Row, Class.new(ActiveRecord::Base) { self.table_name = "sigfactory_built_rows" })
  shelf = SigfactoryArelBuilders.const_set(:Shelf, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_built_shelves"
    has_many :rows, class_name: "SigfactoryArelBuilders::Row", foreign_key: :shelf_id
  end)
  child = SigfactoryArelBuilders.const_set(:Child, Class.new(row))

  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  check.holds("a class answers arel_table with Core of the locked file") do
    method = row.method(:arel_table)
    method.owner == ActiveRecord::Core::ClassMethods && method.source_location&.first == File.join(root, "lib/active_record/core.rb")
  end
  check.holds("a relation answers arel with QueryMethods of the locked file") do
    method = row.all.method(:arel)
    method.owner == ActiveRecord::QueryMethods && method.source_location&.first == File.join(root, "lib/active_record/relation/query_methods.rb")
  end

  rows = check.observing do
    twice = lambda do |read, clear|
      first = read.call
      kept = read.call.equal?(first)
      clear.call
      second = read.call
      [first.class.name, second.class.name, kept && !second.equal?(first)]
    end
    relation = row.where(id: 1)
    collection = shelf.create!(label: "a").rows
    { "arel_table" => twice.(-> { row.arel_table }, -> { row.table_name = "sigfactory_built_shelves"; row.table_name = "sigfactory_built_rows" }),
      "subclass" => twice.(-> { child.arel_table }, -> { child.reset_column_information }),
      "arel" => twice.(-> { relation.arel }, -> { relation.reset }),
      "collection" => twice.(-> { collection.arel }, -> { collection.reset; collection.reset_scope }) }
  end
  check.saw(rows:)
end
