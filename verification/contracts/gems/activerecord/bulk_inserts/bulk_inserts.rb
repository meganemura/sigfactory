# frozen_string_literal: true

# The contract of insert_all and upsert_all: each gives an
# ActiveRecord::Result, never a count, with a row for each row of the table
# that the statement wrote, where the database can return them; and each
# raises for a name in the first row that is no attribute of the model. README.md beside this
# file says what it stands on. update_all and delete_all, which give a
# count, are the contract row_counts.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It writes no signature and gives the gem no type. It
# loads no gem; bulk_inserts_conformance.rb runs the statements.

require_relative "../../../contract"

module Contracts
  class BulkInserts < Contract
    about "insert_all and upsert_all give an ActiveRecord::Result with a row for each row they wrote: insert_all leaves a row out whose key is there, and upsert_all writes over it, where the row has a column beside the key. With returning: false the Result has no row. Both raise for a name in the first row that is no attribute of the model, and for rows with other columns than the first, timestamps aside. It speaks of a table whose key is its only unique index, and of rows that no other constraint of it refuses."
    after "row_counts"

    stands_on "activerecord",
      "lib/active_record/relation.rb" => [
        "ActiveRecord::Relation#insert_all: InsertAll.execute(self, attributes, on_duplicate: :skip, returning: returning, unique_by: unique_by, record_timestamps: record_timestamps)",
        "ActiveRecord::Relation#upsert_all: InsertAll.execute(self, attributes, on_duplicate: on_duplicate, update_only: update_only, returning: returning, unique_by: unique_by, record_timestamps: record_timestamps)"
      ],
      "lib/active_record/insert_all.rb" => [
        "ActiveRecord::InsertAll::<<self#execute: new(relation, c, ...).execute",
        "ActiveRecord::InsertAll#execute: return ActiveRecord::Result.empty if inserts.empty?",
        "ActiveRecord::InsertAll#execute: connection.exec_insert_all to_sql, message",
        "ActiveRecord::InsertAll#verify_attributes: raise ArgumentError, \"All objects being inserted must have the same keys\"",
        "ActiveRecord::InsertAll::Builder#extract_types_for: raise UnknownAttributeError.new(model.new, unknown_column) if unknown_column"
      ]
    at_run_time "the columns of the model's table", free: "the model takes them as a part of the call"
    at_run_time "whether the database can return the rows of an INSERT", free: "SQLite and PostgreSQL can; where one cannot, the result is a Result with no row, so its class is the same"
    at_run_time "whether the rows of upsert_all have a column beside the key", guarded: "the model speaks of rows that have one; the conformance holds that rows of the key alone are left out where the key is there"
    at_run_time "the unique indexes of the table", guarded: "the model speaks of a table whose key is the only one; the conformance runs both calls with another"
    at_run_time "the other constraints of the table", assumed: "none refuses a row of the call; what the call does with such a row is left out"
    observed_by "bulk_inserts_conformance"

    # The rows that each call is given, as [code, label], with the names of
    # their columns. The table holds the codes 1 and 2, each labelled 9.
    GIVEN = {
      "nothing" => [[], "known"], "new" => [[[3, 5], [4, 6]], "known"], "one is there" => [[[2, 5], [3, 6]], "known"],
      "both are there" => [[[1, 5], [2, 6]], "known"], "no such column" => [[[3, 5]], "unknown"], "other names in the second" => [[[3, 5], [4, 6]], "uneven"]
    }.freeze
    BEFORE = [[1, 9], [2, 9]].freeze

    # What each call gave, as the codes of its rows, or the error it
    # raised, and the table after it.
    SEEN = {
      results: {
        "insert_all" => {
          "nothing" => [[], BEFORE], "new" => [[3, 4], [[1, 9], [2, 9], [3, 5], [4, 6]]], "one is there" => [[3], [[1, 9], [2, 9], [3, 6]]],
          "both are there" => [[], BEFORE], "no such column" => ["noColumn", BEFORE], "other names in the second" => ["uneven", BEFORE]
        },
        "upsert_all" => {
          "nothing" => [[], BEFORE], "new" => [[3, 4], [[1, 9], [2, 9], [3, 5], [4, 6]]], "one is there" => [[2, 3], [[1, 9], [2, 5], [3, 6]]],
          "both are there" => [[1, 2], [[1, 5], [2, 6]]], "no such column" => ["noColumn", BEFORE], "other names in the second" => ["uneven", BEFORE]
        }
      }
    }.freeze
    ERRORS = %w[noColumn uneven].freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.pairs(lean, rows) = lean.list(rows.map { |code, label| lean.tuple(code, label) })

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      SEEN.fetch(:results).each do |method, expected|
        rows = results.fetch(method)
        seen = expected.keys.map do |row|
          given, names = GIVEN.fetch(row)
          result, table = rows.fetch(row)
          result = result.is_a?(Array) ? "(.rows #{lean.list(result)})" : lean.tag(ERRORS.include?(result) ? result : "other")
          lean.tuple("(#{method == "insert_all"}, .#{names}, #{pairs(lean, given)})", result, pairs(lean, table))
        end
        lean.decide "agrees", pairs(lean, BEFORE), lean.list(seen), about: "#{method} gave a row for each row it wrote and left the table as the model says."
      end
    end

    def self.examples(_probe, _report) = nil
  end
end
