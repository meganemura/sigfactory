# frozen_string_literal: true

# Runs the reads of the contract on the bundle's own Active Record, on
# tables of its own in memory: on a relation, a has_many collection, one
# with a counter cache, one through another, a query through a collection
# (an association relation), each loaded and not, on rows and on none, and
# on the model's class. to_a and records give an Array of the model's
# records, count, size, and length an Integer, and empty?, any?, none?,
# one?, and many? true or false, with a block and with a pattern too. It
# also checks that each receiver answers with the def of the locked files.
# It runs in the bundle that the conformances share, whose application
# gives Active Record.

require_relative "../../../conformance"

# The collections find their classes by name.
module SigfactoryRelationReads; end

Contracts::Conformance.run("relation_reads", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_read_shelves) do |t|
    t.string :label
    t.integer :counted_count, default: 0
  end
  check.table(:sigfactory_read_rows) do |t|
    t.integer :shelf_id
    t.string :label
  end
  check.table(:sigfactory_read_marks) { |t| t.integer :row_id }
  row = SigfactoryRelationReads.const_set(:Row, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_read_rows"
    has_many :marks, class_name: "SigfactoryRelationReads::Mark", foreign_key: :row_id
  end)
  counted = SigfactoryRelationReads.const_set(:Counted, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_read_rows"
    belongs_to :shelf, class_name: "SigfactoryRelationReads::Shelf", counter_cache: :counted_count, optional: true
  end)
  mark = SigfactoryRelationReads.const_set(:Mark, Class.new(ActiveRecord::Base) { self.table_name = "sigfactory_read_marks" })
  shelf = SigfactoryRelationReads.const_set(:Shelf, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_read_shelves"
    has_many :rows, class_name: "SigfactoryRelationReads::Row", foreign_key: :shelf_id
    has_many :counted, class_name: "SigfactoryRelationReads::Counted", foreign_key: :shelf_id, inverse_of: :shelf
    has_many :marks, through: :rows
  end)

  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  file = ->(name) { File.join(root, "lib/active_record", name) }
  relation = [ActiveRecord::Relation, file.("relation.rb")]
  proxy = [ActiveRecord::Associations::CollectionProxy, file.("associations/collection_proxy.rb")]
  shared = { to_a: relation, to_ary: relation, any?: relation, none?: relation, one?: relation, many?: relation,
             count: [ActiveRecord::Calculations, file.("relation/calculations.rb")],
             length: [ActiveRecord::Delegation, file.("relation/delegation.rb")] }
  answers = lambda do |klass, methods|
    methods.all? do |name, (owner, path)|
      method = klass.instance_method(name)
      method.owner == owner && method.source_location&.first == path
    end
  end
  own = %i[records size empty?]
  check.holds("a relation answers each read with the def of the locked files") { answers.(row.all.class, shared.merge(own.to_h { [_1, relation] })) }
  check.holds("an association relation answers each read with the def of the locked files") do
    answers.(shelf.new.rows.where(label: "x").class, shared.merge(own.to_h { [_1, relation] }))
  end
  check.holds("a collection answers each read with the def of the locked files") { answers.(shelf.new.rows.class, shared.merge(own.to_h { [_1, proxy] })) }
  check.holds("a model's class answers count and the predicates with the delegate line of Querying") do
    answers.(row.singleton_class, %i[count any? none? one? many?].to_h { [_1, [ActiveRecord::Querying, file.("querying.rb")]] })
  end

  truth = [true, false].freeze
  # The predicates and the count on something that holds the number of
  # rows, with no argument, with a block, and with a pattern.
  asks = lambda do |held, number|
    held.count == number && held.count(:id) == number && held.count("id") == number && held.count { false } == 0 &&
      held.any? == number.positive? && held.none? == number.zero? && held.one? == (number == 1) && held.many? == (number > 1) &&
      [held.any? { false }, held.none? { false }, held.one? { false }, held.many? { false }] == [false, true, false, false] &&
      [held.any?(String), held.none?(String), held.one?(String)] == [false, true, false] &&
      [held.any?, held.none?, held.one?, held.many?].all? { truth.include?(_1) }
  end
  # Every read, on a fresh receiver each time, since a read may load it.
  reads = lambda do |fresh, number, model|
    array = ->(value) { value.instance_of?(Array) && value.size == number && value.all? { _1.instance_of?(model) } }
    array.(fresh.().to_a) && array.(fresh.().to_ary) && array.(fresh.().records) &&
      %i[count size length].all? { fresh.().public_send(_1) == number } && fresh.().empty? == number.zero? &&
      asks.(fresh.(), number)
  end

  check.observing do
    # A shelf for each number of rows a predicate tells apart.
    shelves = [0, 1, 3].to_h do |number|
      made = shelf.create!(label: "holds #{number}")
      number.times { |index| mark.create!(row_id: counted.create!(shelf: made, label: "row #{index}").id) }
      [number, made.id]
    end
    receivers = {
      "a relation" => [row, ->(id) { row.where(shelf_id: id) }],
      "a relation with a limit" => [row, ->(id) { row.where(shelf_id: id).limit(5) }],
      "a relation with a join it loads" => [row, ->(id) { row.where(shelf_id: id).eager_load(:marks) }],
      "a collection" => [row, ->(id) { shelf.find(id).rows }],
      "a collection with a counter cache" => [counted, ->(id) { shelf.find(id).counted }],
      "a collection through another" => [mark, ->(id) { shelf.find(id).marks }],
      "a query through a collection" => [row, ->(id) { shelf.find(id).rows.where.not(label: nil) }]
    }
    receivers.each do |name, (model, made)|
      check.holds("#{name} gives its records, its counts, and its answers") do
        shelves.all? { |number, id| reads.(-> { made.(id) }, number, model) }
      end
      check.holds("#{name}, loaded, gives its records, its counts, and its answers") do
        shelves.all? { |number, id| reads.(-> { made.(id).tap(&:load) }, number, model) }
      end
    end
    check.holds("a relation made with none gives no record, zero, and its answers") { reads.(-> { row.none }, 0, row) }
    check.holds("a collection of an owner with no row counts the records it was given") do
      owner = shelf.new
      owner.rows.build(label: "new")
      [owner.rows.size, owner.rows.length, owner.rows.empty?, owner.rows.any?] == [1, 1, false, true]
    end
    check.holds("a query through a collection is an association relation") { shelf.new.rows.where(label: "x").is_a?(ActiveRecord::AssociationRelation) }
    # What the contract leaves out: nothing types a grouped relation.
    check.holds("a grouped relation counts by its group") { row.group(:shelf_id).count.is_a?(Hash) && row.group(:shelf_id).size.is_a?(Hash) }
    check.holds("a model's class gives its count and its answers") do
      counts = [4, 1, 0].map do |number|
        row.where.not(id: row.order(:id).limit(number).ids).delete_all
        asks.(row, number)
      end
      counts.all?
    end
  end
end
