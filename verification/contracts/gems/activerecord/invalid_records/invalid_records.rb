# frozen_string_literal: true

# The contract of the record of an ActiveRecord::RecordInvalid, where the
# app's code only rescues the error and never makes one. README.md beside
# this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; invalid_records_conformance.rb raises
# the error each way Active Record does.

require_relative "../../../contract"

module Contracts
  class InvalidRecords < Contract
    about "The record of an ActiveRecord::RecordInvalid is an Active Record object, where the app's code never makes the error itself."

    stands_on "activerecord",
      "lib/active_record/validations.rb" => [
        "ActiveRecord::RecordInvalid#initialize: @record = record",
        "ActiveRecord::Validations#raise_validation_error: raise(RecordInvalid.new(self))"
      ],
      "lib/active_record/autosave_association.rb" => [
        "ActiveRecord::AutosaveAssociation#save_collection_association: raise(RecordInvalid.new(association.owner)) unless saved"
      ],
      "lib/active_record/associations/singular_association.rb" => [
        "ActiveRecord::Associations::SingularAssociation#_create_record: record = build_record(attributes, &block)",
        "ActiveRecord::Associations::SingularAssociation#_create_record: raise RecordInvalid.new(record) if !saved && raise_error"
      ]
    at_run_time "the errors the app makes", guarded: "raise ActiveRecord::RecordInvalid with no record gives an error whose record is nil, so the type " \
      "stands only where every file of the app and its tests names the class to rescue it or to ask for it (the passed_records gate)"
    at_run_time "the errors a gem makes", assumed: "a gem that makes the error hands it an Active Record object, and no code makes one through a name " \
      "built at run time"
    observed_by "invalid_records_conformance"

    gives "ActiveRecord::RecordInvalid#record", "() -> ::ActiveRecord::Base", reads: "@record", expands: "passed_records",
      by: ["ActiveRecord::RecordInvalid#initialize", "ActiveRecord::Validations#raise_validation_error",
           "ActiveRecord::AutosaveAssociation#save_collection_association", "ActiveRecord::Associations::SingularAssociation#_create_record"]

    # Whether the record of the error each way of saving raised is the one
    # that was invalid, and an Active Record object.
    SEEN = { raised: %w[save! create! validate! create_association! autosaved].to_h { [_1, [true, true]] } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean raises the error each way the conformance did on its model.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("raised")
      ways = { "save!" => ".validation", "create!" => ".validation", "validate!" => ".validation", "create_association!" => ".singular", "autosaved" => ".collection" }
      rows = seen.map { |name, (same, record)| lean.tuple(ways.fetch(name), lean.tuple(same ? "true" : "false", record ? "true" : "false")) }
      lean.decide "agrees", lean.list(rows), about: "Each error the conformance rescued held the record the model gives."
    end

    def self.examples(_probe, _report) = nil
  end
end
