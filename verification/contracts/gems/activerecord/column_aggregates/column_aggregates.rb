# frozen_string_literal: true

# The contract of the calculations over one column: minimum, maximum, and
# average give a value or nil where no row has one, and sum gives a number
# there. What class the value has hangs on the column's type and on the
# call. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It writes no signature and gives the gem no type. It
# loads no gem; column_aggregates_conformance.rb runs the calculations.

require_relative "../../../contract"

module Contracts
  class ColumnAggregates < Contract
    about "minimum, maximum, and average of a column give nil where no row has a value, and else a value of the column's type (a decimal with no scale is read as an Integer, and the average of an integer or a decimal as a BigDecimal); sum gives the column's zero there, and the Integer 0 on a relation made with none; with group each gives a Hash of them. It speaks of relations with no limit and no offset."
    after "collection_counts"

    stands_on "activerecord",
      "lib/active_record/relation/calculations.rb" => [
        "ActiveRecord::Calculations#minimum: calculate(:minimum, column_name)",
        "ActiveRecord::Calculations#maximum: calculate(:maximum, column_name)",
        "ActiveRecord::Calculations#average: calculate(:average, column_name)",
        "ActiveRecord::Calculations#sum: def sum(initial_value_or_column = 0, &block)",
        "ActiveRecord::Calculations#calculate: result = group_values.any? ? Hash.new : 0",
        "ActiveRecord::Calculations#calculate: result = group_values.any? ? Hash.new : nil",
        "ActiveRecord::Calculations#perform_calculation: execute_grouped_calculation(operation, column_name, distinct)",
        "ActiveRecord::Calculations#perform_calculation: execute_simple_calculation(operation, column_name, distinct)",
        "ActiveRecord::Calculations#execute_simple_calculation: type_cast_calculated_value(result.cast_values.first, operation, type)",
        "ActiveRecord::Calculations#execute_grouped_calculation: result[key] = type_cast_calculated_value(row[column_alias], operation, type)",
        "ActiveRecord::Calculations#type_cast_calculated_value: type.deserialize(value || 0)",
        "ActiveRecord::Calculations#type_cast_calculated_value: value&.to_d",
        "ActiveRecord::Calculations#type_cast_calculated_value: type.deserialize(value)"
      ]
    at_run_time "the type of the column", free: "the model takes it as a part of the call; an attribute that a model declares with a type of its own gives what that type makes"
    at_run_time "the number that the database gives for a sum or an average of a column that holds no numbers", free: "the model says a number, and the conformance shows what SQLite gives"
    at_run_time "the offset and the limit of the relation", guarded: "the model speaks of relations with neither; the conformance holds that an offset leaves no value"
    at_run_time "@none", free: "a relation made with none gives nil, or the Integer 0 for a sum, without a statement"
    observed_by "column_aggregates_conformance"

    KINDS = %w[integer decimal units float string boolean datetime date enum].freeze
    # The relations that each column is asked on, in the order of a row.
    ROWS = %w[none empty nils values].freeze

    # What each call gave, by the kind of the column: on a relation made
    # with none, on one with no row, on one whose rows hold nil alone, and
    # on one whose rows hold values.
    SEEN = {
      results: {
        "sum" => {
          "integer" => %w[whole whole whole whole], "decimal" => %w[whole big big big], "units" => %w[whole whole whole whole], "float" => %w[whole float float float],
          "string" => %w[whole text text text], "boolean" => %w[whole bool bool bool], "datetime" => %w[whole whole whole float],
          "date" => %w[whole whole whole float], "enum" => %w[whole whole whole whole]
        },
        "average" => {
          "integer" => %w[nothing nothing nothing big], "decimal" => %w[nothing nothing nothing big], "units" => %w[nothing nothing nothing big], "float" => %w[nothing nothing nothing float],
          "string" => %w[nothing nothing nothing text], "boolean" => %w[nothing nothing nothing bool], "datetime" => %w[nothing nothing nothing float],
          "date" => %w[nothing nothing nothing float], "enum" => %w[nothing nothing nothing big]
        },
        "minimum" => {
          "integer" => %w[nothing nothing nothing whole], "decimal" => %w[nothing nothing nothing big], "units" => %w[nothing nothing nothing whole], "float" => %w[nothing nothing nothing float],
          "string" => %w[nothing nothing nothing text], "boolean" => %w[nothing nothing nothing bool], "datetime" => %w[nothing nothing nothing time],
          "date" => %w[nothing nothing nothing day], "enum" => %w[nothing nothing nothing whole]
        },
        "maximum" => {
          "integer" => %w[nothing nothing nothing whole], "decimal" => %w[nothing nothing nothing big], "units" => %w[nothing nothing nothing whole], "float" => %w[nothing nothing nothing float],
          "string" => %w[nothing nothing nothing text], "boolean" => %w[nothing nothing nothing bool], "datetime" => %w[nothing nothing nothing time],
          "date" => %w[nothing nothing nothing day], "enum" => %w[nothing nothing nothing whole]
        }
      }
    }.freeze
    GIVES = %w[nothing whole big float text bool time day].freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      SEEN.fetch(:results).each_key do |operation|
        kinds = results.fetch(operation)
        seen = KINDS.flat_map do |kind|
          ROWS.zip(kinds.fetch(kind)).map do |rows, given|
            lean.tuple("(.#{operation}, .#{kind}, .#{rows})", lean.tag(GIVES.include?(given) ? given : "other"))
          end
        end
        lean.decide "agrees", lean.list(seen), about: "#{operation} gave the class that the column's type makes."
      end
    end

    def self.examples(_probe, _report) = nil
  end
end
