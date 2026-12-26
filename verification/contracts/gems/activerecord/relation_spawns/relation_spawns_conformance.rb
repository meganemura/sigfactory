# frozen_string_literal: true

# Runs the query methods of the contract on the bundle's own Active
# Record, on tables of its own in memory: on a relation, a query through a
# collection, a collection, one through another, and the model's class,
# with no scope open and inside the scoping of a relation and of an
# association relation. Each gives a new relation of the receiver's class
# (of a collection, the association relation class), with its value set.
# It also checks that each receiver answers with the def of the locked
# files. It runs in the bundle that the conformances share, whose
# application gives Active Record.

require_relative "../../../conformance"

# The collections find their classes by name.
module SigfactoryRelationSpawns; end

Contracts::Conformance.run("relation_spawns", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_spawn_shelves) { |t| t.string :label }
  check.table(:sigfactory_spawn_rows) do |t|
    t.integer :shelf_id
    t.string :label
  end
  check.table(:sigfactory_spawn_marks) { |t| t.integer :row_id }
  row = SigfactoryRelationSpawns.const_set(:Row, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_spawn_rows"
    has_many :marks, class_name: "SigfactoryRelationSpawns::Mark", foreign_key: :row_id
  end)
  mark = SigfactoryRelationSpawns.const_set(:Mark, Class.new(ActiveRecord::Base) { self.table_name = "sigfactory_spawn_marks" })
  shelf = SigfactoryRelationSpawns.const_set(:Shelf, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_spawn_shelves"
    has_many :rows, class_name: "SigfactoryRelationSpawns::Row", foreign_key: :shelf_id
    has_many :marks, through: :rows
  end)

  # Each method with arguments it takes, and the value of the copy it sets.
  calls = {
    limit: [[2], ->(given) { given.limit_value == 2 }],
    offset: [[1], ->(given) { given.offset_value == 1 }],
    distinct: [[], ->(given) { given.distinct_value == true }],
    readonly: [[], ->(given) { given.readonly_value == true }],
    lock: [[], ->(given) { given.lock_value == true }],
    strict_loading: [[], ->(given) { given.strict_loading_value == true }],
    reverse_order: [[], ->(given) { given.order_values.any? }],
    references: [[:marks], ->(given) { given.references_values.map(&:to_s).include?("marks") }],
    having: [["COUNT(*) > ?", 1], ->(given) { given.having_clause.any? }],
    unscope: [[:order], ->(given) { given.unscope_values.include?(:order) }],
    annotate: [["note"], ->(given) { given.annotate_values == ["note"] }],
    excluding: [[], ->(given) { given.where_clause.any? }],
    without: [[], ->(given) { given.where_clause.any? }],
    with: [[{ kept: "SELECT 1" }], ->(given) { given.with_values.any? }],
    with_recursive: [[{ kept: ["SELECT 1", "SELECT 1"] }], ->(given) { given.with_values.any? }],
    except: [[:order], ->(given) { !given.values.key?(:order) }],
    only: [[:where], ->(given) { given.values.keys - [:where] == [] }]
  }
  none = { distinct: [false], readonly: [false], lock: [false], strict_loading: [false], having: [nil], limit: [nil] }
  on_class = calls.keys - %i[reverse_order with]

  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  file = ->(name) { File.join(root, "lib/active_record", name) }
  answers = lambda do |klass, methods|
    methods.all? do |name, (owner, path)|
      method = klass.instance_method(name)
      method.owner == owner && method.source_location&.first == path
    end
  end
  relation = calls.keys.to_h { [_1, [ActiveRecord::QueryMethods, file.("relation/query_methods.rb")]] }
                  .merge(%i[except only].to_h { [_1, [ActiveRecord::SpawnMethods, file.("relation/spawn_methods.rb")]] })
                  .merge(%i[load reload].to_h { [_1, [ActiveRecord::Relation, file.("relation.rb")]] })
  check.holds("a relation answers each method with the def of the locked files") { answers.(row.all.class, relation) }
  check.holds("an association relation answers each method with the def of the locked files") { answers.(shelf.new.rows.where(label: "x").class, relation) }
  check.holds("a collection answers each method with its delegate line") do
    answers.(shelf.new.rows.class, calls.keys.to_h { [_1, [ActiveRecord::Associations::CollectionProxy, file.("associations/collection_proxy.rb")]] })
  end
  check.holds("a model's class answers each method with the delegate line of Querying") do
    answers.(row.singleton_class, on_class.to_h { [_1, [ActiveRecord::Querying, file.("querying.rb")]] })
  end
  check.holds("a model's class answers all and unscoped with the defs of the locked files") do
    answers.(row.singleton_class, all: [ActiveRecord::Scoping::Named::ClassMethods, file.("scoping/named.rb")],
                                  unscoped: [ActiveRecord::Scoping::Default::ClassMethods, file.("scoping/default.rb")])
  end

  # Every method on a receiver gives a new relation of the class, for the
  # model, that holds the value, and with arguments that set nothing too.
  gives = lambda do |fresh, model, made, names|
    names.all? do |name|
      arguments, held = calls.fetch(name)
      receiver = fresh.()
      given = receiver.public_send(name, *arguments)
      given.instance_of?(made) && given.model == model && !given.equal?(receiver) && held.(given) &&
        (!none.key?(name) || fresh.().public_send(name, *none.fetch(name)).instance_of?(made))
    end
  end

  check.observing do
    owner = shelf.create!(label: "a")
    3.times { |index| mark.create!(row_id: row.create!(shelf_id: owner.id, label: "row #{index}").id) }
    own = ->(model) { model.const_get(:ActiveRecord_Relation, false) }
    associated = ->(model) { model.const_get(:ActiveRecord_AssociationRelation, false) }
    receivers = {
      "a relation" => [row, own, -> { row.unscoped.where(shelf_id: owner.id).order(:id) }],
      "a query through a collection" => [row, associated, -> { owner.rows.order(:id) }],
      "a collection" => [row, associated, -> { owner.rows }],
      "a collection through another" => [mark, associated, -> { owner.marks }],
      "a new owner's collection" => [row, associated, -> { shelf.new.rows }]
    }
    # What is open on the models while the methods run, a second scope of
    # the same collection among them.
    around = {
      "with no scope open" => ->(&run) { run.call },
      "inside the scoping of a relation" => ->(&run) { row.where(label: "row 0").scoping { mark.where(id: 1).scoping(&run) } },
      "inside the scoping of a collection" => ->(&run) { owner.rows.scoping { owner.marks.scoping(&run) } },
      "inside the scoping of a relation, for every query" => ->(&run) { row.where(label: "row 0").scoping(all_queries: true, &run) }
    }
    around.each do |place, open|
      receivers.each do |name, (model, made, fresh)|
        check.holds("#{name} gives a relation of its class #{place}") { open.() { gives.(fresh, model, made.(model), calls.keys) } }
      end
      check.holds("the scope that is open gives a relation of its class #{place}") do
        open.() { [row, mark].all? { |model| (scope = model.current_scope).nil? || gives.(-> { scope }, model, scope.class, calls.keys) } }
      end
      # The class of the scope that is open, or the relation's.
      check.holds("a model's class gives a relation of the open scope's class #{place}") do
        open.() do
          [row, mark].all? do |model|
            made = model.current_scope&.class || own.(model)
            [own.(model), associated.(model)].include?(made) && model.all.instance_of?(made) && gives.(-> { model }, model, made, on_class) && model.unscoped.instance_of?(own.(model))
          end
        end
      end
    end
    check.holds("unscoped with a block gives what the block gives") { row.unscoped { 7 } == 7 }
    check.holds("load and reload give the receiver itself") do
      [row.all, owner.rows.where(label: "row 0")].all? { |given| given.load.equal?(given) && given.load { nil }.equal?(given) && given.reload.equal?(given) }
    end
    check.holds("excluding a record and a relation leaves them out") do
      first, *others = row.order(:id).to_a
      row.order(:id).excluding(first).to_a == others && row.order(:id).without(row.where(id: first.id)).to_a == others && owner.rows.excluding(first).order(:id).to_a == others
    end
    check.holds("a limit that is no number raises") do
      # Rails 8.0 and older raise when the relation loads.
      row.limit("few").to_a
      false
    rescue ArgumentError
      true
    end
  end
end
