# frozen_string_literal: true

# Reads a record of its own table again, as it is, with a change, and with
# a lock, on a class with Active Storage's module and a composed value and
# on one without, and says of each call whether it gave the very record.

require_relative "../../../conformance"

Contracts::Conformance.run("record_reloads", database: :memory, plan: :required) do |check|
  require "active_storage"
  require "active_storage/attached"

  check.table(:parcels_for_reloads) { |t| t.string :label }
  parcel = Class.new(ActiveRecord::Base) do
    self.table_name = "parcels_for_reloads"
    def self.name = "ParcelForReloads"
  end
  stored = Class.new(parcel) do
    include ActiveStorage::Attached::Model
    composed_of :title, class_name: "String", mapping: %w[label to_s]
    def self.name = "StoredForReloads"
  end
  chain = lambda do |record|
    found = record.method(:reload)
    owners = []
    while found
      owners << "#{found.owner.name}#reload"
      found = found.super_method
    end
    owners
  end
  expected = %w[ActiveRecord::Aggregations ActiveStorage::Attached::Model ActiveRecord::AutosaveAssociation ActiveRecord::AttributeMethods::Dirty
    ActiveRecord::Persistence].map { "#{_1}#reload" }
  check.holds("the five defs answer reload, one after the other") { chain.(stored.new) == expected && chain.(parcel.new) - expected == [] }

  gave = lambda do |record, &call|
    result = check.observing { call.(record) }
    result.equal?(record) ? "self" : "other"
  rescue ActiveRecord::RecordNotFound
    "raised"
  end
  row = -> { parcel.create!(label: "A") }
  check.saw(gave: {
    "reload" => gave.(row.()) { _1.reload },
    "reload_of_a_changed_record" => gave.(row.().tap { |each| each.label = "B" }) { _1.reload },
    "reload_with_a_lock" => gave.(row.()) { _1.reload(lock: true) },
    "reload_with_active_storage" => gave.(stored.find(row.().id)) { _1.reload },
    "reload_of_a_deleted_row" => gave.(row.().tap { |each| parcel.where(id: each.id).delete_all }) { _1.reload },
    "reload_of_a_new_record" => gave.(parcel.new) { _1.reload }
  })
end
