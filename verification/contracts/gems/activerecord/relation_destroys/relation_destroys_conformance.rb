# frozen_string_literal: true

# Runs destroy_all and destroy_by on the bundle's own Active Record, on
# tables of its own in memory: on a relation, a query through a
# collection, and the model's class, with rows and with none, inside the
# scoping of either relation, and where a callback halts each destroy.
# Each gives an Array of the records it loaded. It also checks that each
# receiver answers with the def of the locked files. It runs in the bundle
# that the conformances share, whose application gives Active Record.

require_relative "../../../conformance"

# The collection finds its class by name.
module SigfactoryRelationDestroys; end

Contracts::Conformance.run("relation_destroys", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_destroyed_shelves) { |t| t.string :label }
  check.table(:sigfactory_destroyed_rows) do |t|
    t.integer :shelf_id
    t.string :label
  end
  row = SigfactoryRelationDestroys.const_set(:Row, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_destroyed_rows"
    before_destroy { throw :abort if label == "kept" }
  end)
  shelf = SigfactoryRelationDestroys.const_set(:Shelf, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_destroyed_shelves"
    has_many :rows, class_name: "SigfactoryRelationDestroys::Row", foreign_key: :shelf_id
  end)

  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  answers = lambda do |klass, owner, file|
    %i[destroy_all destroy_by].all? do |name|
      method = klass.instance_method(name)
      method.owner == owner && method.source_location&.first == File.join(root, "lib/active_record", file)
    end
  end
  check.holds("a relation answers both with Relation of the locked file") { answers.(row.all.class, ActiveRecord::Relation, "relation.rb") }
  check.holds("an association relation answers both with Relation of the locked file") do
    answers.(shelf.new.rows.where(label: nil).class, ActiveRecord::Relation, "relation.rb")
  end
  check.holds("a model's class answers both with the delegate line of Querying") { answers.(row.singleton_class, ActiveRecord::Querying, "querying.rb") }

  check.observing do
    owner = shelf.create!(label: "a")
    # A run on new rows gives the ones it loaded, as an Array of the model.
    gives = lambda do |label, left, &run|
      ids = Array.new(2) { row.create!(label:, shelf_id: owner.id).id }
      given = run.call(label)
      good = given.instance_of?(Array) && given.all?(row) && given.map(&:id).sort == ids && row.where(id: ids).count == left
      row.delete_all
      good
    end
    runs = {
      "a relation" => [->(label) { row.where(label:).destroy_all }, ->(label) { row.where(shelf_id: owner.id).destroy_by(label:) }],
      "an association relation" => [->(label) { owner.rows.where(label:).destroy_all }, ->(label) { owner.rows.order(:id).destroy_by(label:) }],
      "a model's class" => [->(_label) { row.destroy_all }, ->(label) { row.destroy_by(label:) }],
      "a model's class inside the scoping of a collection" => [->(_label) { owner.rows.scoping { row.destroy_all } }, ->(label) { owner.rows.scoping { row.destroy_by(label:) } }]
    }
    runs.each do |receiver, both|
      check.holds("#{receiver} gives the records it destroyed") { both.all? { gives.("gone", 0, &_1) } }
      check.holds("#{receiver} gives the records whose destroy a callback halted") { both.all? { gives.("kept", 2, &_1) } }
      check.holds("#{receiver} gives an empty Array where it finds none") { both.all? { |run| run.call("none") == [] } }
    end
  end
end
