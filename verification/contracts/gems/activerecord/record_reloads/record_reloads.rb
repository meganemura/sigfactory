# frozen_string_literal: true

# The contract of a record that is read again: reload gives the record it
# is called on. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; record_reloads_conformance.rb runs the
# method on a record of its own.

require_relative "../../../contract"

module Contracts
  class RecordReloads < Contract
    about "reload of a record gives the record itself."

    # A record answers reload with the first of these, and each but
    # Persistence's hands on what the next one gives.
    # composed_of puts Aggregations ahead of the rest on its model.
    CHAIN = %w[ActiveRecord::Aggregations ActiveStorage::Attached::Model ActiveRecord::AutosaveAssociation ActiveRecord::AttributeMethods::Dirty
      ActiveRecord::Persistence].map { "#{_1}#reload" }.freeze

    stands_on "activerecord",
      "lib/active_record/persistence.rb" => ["ActiveRecord::Persistence#reload: self"],
      "lib/active_record/attribute_methods/dirty.rb" => ["ActiveRecord::AttributeMethods::Dirty#reload: super.tap do"],
      "lib/active_record/aggregations.rb" => ["ActiveRecord::Aggregations#reload: super"],
      "lib/active_record/autosave_association.rb" => ["ActiveRecord::AutosaveAssociation#reload: super"]
    # An app that loads no Active Storage has no such module on its records.
    stands_on "activestorage", { "lib/active_storage/attached/model.rb" => ["ActiveStorage::Attached::Model#reload: super.tap { @attachment_changes = nil }"] }, where_loaded: true
    at_run_time "the row in the database", free: "a row that is gone raises, and so does a record that was never saved, and no record is given"
    at_run_time "the module that answers super",
      guarded: "each reload stands on the ones of Active Record behind it, and a definition that answers ahead of one of them with another type, as a gem's module on Active Record's base does, " \
        "takes the type from that one, and so from every one that hands on what it gives"
    # It reads a record again as it is, with a change, and with a lock.
    observed_by "record_reloads_conformance"

    TYPE = "(?untyped) -> self"
    # Each stands on Active Record's own behind it. One of Active Storage in
    # between is a type of its own, or takes theirs: a module that answers
    # ahead has to give the same type.
    CHAIN.each_with_index do |reload, at|
      gives reload, TYPE, by: [reload, *CHAIN.drop(at + 1).grep(/\AActiveRecord/)], kept_names: ["tap"]
    end

    # What each call of the conformance gave.
    SEEN = { "reload" => "self", "reload_of_a_changed_record" => "self", "reload_with_a_lock" => "self", "reload_with_active_storage" => "self",
             "reload_of_a_deleted_row" => "raised", "reload_of_a_new_record" => "raised" }.freeze

    def self.write(page)
      page.observed(gave: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("gave")
      lean.decide "agrees", lean.list(SEEN.keys.map { |call| lean.tag(seen.fetch(call)) }), about: "Each call gave the record it was called on, or raised."
    end

    def self.examples(_probe, _report) = nil
  end
end
