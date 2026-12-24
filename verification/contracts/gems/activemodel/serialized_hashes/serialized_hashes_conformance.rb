# frozen_string_literal: true

# Reads serializable_hash and as_json on records and on a class with Active
# Model alone: with no option, with a list of names, with a method, an
# association, and a root, and behind a module that hands on what super
# gives.

require_relative "../../../conformance"

Contracts::Conformance.run("serialized_hashes", database: :memory, plan: :required) do |check|
  require "active_model"

  check.table(:parcels_as_hashes) { |t| t.string :label; t.string :type; t.integer :box_id }
  parcel = Class.new(ActiveRecord::Base) do
    self.table_name = "parcels_as_hashes"
    self.inheritance_column = "type"
    def self.name = "ParcelAsHash"
    belongs_to :box, anonymous_class: self, optional: true, foreign_key: :box_id
    def size = 3
  end
  handed = Module.new do
    def serializable_hash(options = nil) = super({ except: [:label], **options.to_h })
  end
  kept = Class.new(parcel) do
    include handed
    def self.name = "KeptAsHash"
    def self.sti_name = nil
  end
  plain = Class.new do
    include ActiveModel::Serializers::JSON
    attr_accessor :label
    def self.name = "PlainAsHash"
    def attributes = { "label" => nil }
  end

  box = parcel.create!(label: "B")
  record = parcel.create!(label: "A", box: box)
  check.holds("Active Record's def answers a record, and Active Model's a class without it") do
    [record, plain.new].map { _1.method(:serializable_hash).owner.name } == %w[ActiveRecord::Serialization ActiveModel::Serialization] &&
      kept.new.method(:serializable_hash).owner == handed
  end
  gave = check.observing do
    {
      "attributes" => record.serializable_hash,
      "only" => record.serializable_hash(only: [:label]),
      "methods" => record.serializable_hash(only: [:label], methods: :size),
      "include" => record.serializable_hash(include: :box),
      "root" => plain.new.as_json(root: true),
      "json" => record.as_json,
      "json_only" => record.as_json(only: [:label], methods: [:size]),
      "json_root" => record.as_json(root: "parcel"),
      "handed_on" => kept.new(label: "A").as_json
    }
  end
  check.holds("the keys are Strings") { gave.values.flat_map(&:keys).all?(String) && gave.fetch("json_only") == { "label" => "A", "size" => 3 } }
  check.saw(gave: gave.transform_values { _1.class.name })
end
