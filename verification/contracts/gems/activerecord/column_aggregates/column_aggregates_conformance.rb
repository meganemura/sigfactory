# frozen_string_literal: true

# Runs sum, average, minimum, and maximum of a column of each type on a
# table of its own in memory: on a relation made with none, on one with no
# row, on one whose rows hold nil, and on one whose rows hold values, and
# hands the contract the class of each result. It also holds a grouped
# calculation to what each group gives by itself.

require_relative "../../../conformance"

module SigfactoryColumnAggregates; end

Contracts::Conformance.run("column_aggregates", database: :memory, plan: :required) do |check|
  kinds = %w[integer decimal units float string boolean datetime date enum]
  check.table(:sigfactory_aggregated_rows) do |t|
    t.string :shelf
    t.integer :integer
    t.decimal :decimal, precision: 8, scale: 2
    t.decimal :units, precision: 10
    t.decimal :boxes, precision: 10, scale: 0
    t.float :float
    t.string :string
    t.boolean :boolean
    t.datetime :datetime
    t.date :date
    t.integer :enum
  end
  row = SigfactoryColumnAggregates.const_set(:Row, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_aggregated_rows"
    enum :enum, { low: 1, high: 3 }
  end)
  classes = { NilClass => "nothing", Integer => "whole", BigDecimal => "big", Float => "float", String => "text", TrueClass => "bool", FalseClass => "bool",
              ActiveSupport::TimeWithZone => "time", Time => "time", Date => "day" }

  results = check.observing do
    row.create!(shelf: "nils")
    row.create!(shelf: "values", integer: 1, decimal: "1.5", units: 1, boxes: 1, float: 1.5, string: "a", boolean: false, datetime: Time.utc(2026, 1, 2), date: Date.new(2026, 1, 2), enum: :low)
    row.create!(shelf: "values", integer: 2, decimal: "2.5", units: 2, boxes: 2, float: 2.5, string: "b", boolean: true, datetime: Time.utc(2026, 1, 3), date: Date.new(2026, 1, 3), enum: :high)
    relations = [row.none, row.where(shelf: "missing"), row.where(shelf: "nils"), row.where(shelf: "values")]

    check.holds("the model and a relation of all its rows give the same, and each call the class of its column") do
      [row.minimum(:integer), row.all.minimum(:integer), row.sum(:decimal), row.average(:integer), row.maximum(:enum)] == [1, 1, BigDecimal("4"), BigDecimal("1.5"), 3]
    end
    check.holds("an offset skips the one row of the result, so no value is left") do
      page = row.order(:id).limit(1).offset(1)
      [page.minimum(:integer), page.maximum(:integer), page.average(:integer), page.sum(:integer)] == [nil, nil, nil, 0]
    end
    check.holds("a scale of 0 is no scale") { %i[sum average minimum maximum].all? { |call| row.public_send(call, :units).eql?(row.public_send(call, :boxes)) } }
    %w[sum average minimum maximum].to_h do |operation|
      check.holds("#{operation} with group gives a Hash of what each group gives by itself, and an empty one for no group") do
        kinds.all? do |kind|
          by_shelf = row.group(:shelf).public_send(operation, kind)
          alone = %w[nils values].to_h { |shelf| [shelf, row.where(shelf:).public_send(operation, kind)] }
          by_shelf == alone && [row.none, row.where(shelf: "missing")].all? { |none| none.group(:shelf).public_send(operation, kind) == {} }
        end
      end
      [operation, kinds.to_h { |kind| [kind, relations.map { |relation| relation.public_send(operation, kind).class.then { classes.fetch(_1, _1.name) } }] }]
    end
  end
  check.saw(results:)
end
