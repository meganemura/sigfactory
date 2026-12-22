# frozen_string_literal: true

# Raises ActiveRecord::RecordInvalid each way Active Record does, on tables
# of its own in memory, and looks at the record of each error.

require_relative "../../../conformance"

# An association finds its class by name.
module SigfactoryInvalidRecords; end

Contracts::Conformance.run("invalid_records", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_invalid_shelves) { |t| t.string :label }
  check.table(:sigfactory_invalid_rows) { |t| t.integer :shelf_id; t.string :label }
  row = SigfactoryInvalidRecords.const_set(:Row, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_invalid_rows"
    validates :label, presence: true
    before_save { throw :abort if label == "held" }
  end)
  shelf = SigfactoryInvalidRecords.const_set(:Shelf, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_invalid_shelves"
    has_many :rows, class_name: "SigfactoryInvalidRecords::Row", foreign_key: :shelf_id, autosave: true
    has_one :row, class_name: "SigfactoryInvalidRecords::Row", foreign_key: :shelf_id
  end)

  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  check.holds("the error answers record with its own reader of the locked file") do
    method = ActiveRecord::RecordInvalid.instance_method(:record)
    method.owner == ActiveRecord::RecordInvalid && method.source_location&.first == File.join(root, "lib/active_record/validations.rb")
  end

  raised = check.observing do
    rescued = lambda do |expected, &work|
      work.call
      nil
    rescue ActiveRecord::RecordInvalid => error
      [expected.nil? || error.record.equal?(expected), error.record.is_a?(ActiveRecord::Base)]
    end
    invalid = row.new
    # The collection's save fails after its owner is written: the error
    # holds the owner.
    owner = shelf.create!(label: "a")
    owner.rows.build(label: "held")
    { "save!" => rescued.(invalid) { invalid.save! }, "create!" => rescued.(nil) { row.create! }, "validate!" => rescued.(invalid) { invalid.validate! },
      "create_association!" => rescued.(nil) { shelf.create!(label: "b").create_row! },
      "autosaved" => rescued.(owner) { owner.save! } }
  end
  check.saw(raised:)
end
