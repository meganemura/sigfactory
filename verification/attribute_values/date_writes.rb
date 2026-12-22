# frozen_string_literal: true

# By which calls a plain number gets into a date or time attribute, and
# whether it is still there when the record is loaded again. Run it in an app
# with a SQLite database it may add tables to:
#
#   bin/rails runner date_writes.rb

require "yaml"
ActiveRecord::Schema.verbose = false
connection = ActiveRecord::Base.connection
connection.create_table(:rooms, force: true) { |t| t.string :name }
connection.create_table(:slots, force: true) do |t|
  t.references :room
  t.date :on
  t.datetime :at
  t.string :name
  t.index :name, unique: true
end
class Room < ApplicationRecord
  has_many :slots
  accepts_nested_attributes_for :slots
end
class Slot < ApplicationRecord
  belongs_to :room, optional: true
  scope :at_three, -> { where(at: 3) }
end
class DefaultSlot < ApplicationRecord
  self.table_name = "slots"
  attribute :at, :datetime, default: 3
end
class NormalSlot < ApplicationRecord
  self.table_name = "slots"
  normalizes :at, with: ->(value) { value.to_i }
end
class ScopedSlot < ApplicationRecord
  self.table_name = "slots"
  default_scope { where(at: 3) }
end

time = Time.utc(2024, 1, 2)
saved = -> { Slot.create!(at: time, on: time.to_date, name: SecureRandom.hex(4)) }
text = JSON.parse('{"at": 3}')

# The name `at` stands in the code: in a call that writes.
SPELLED = {
  "new(at: v)" => -> { Slot.new(at: 3) },
  "create!(at: v)" => -> { Slot.create!(at: 3) },
  "at = v" => -> { saved.().tap { _1.at = 3; _1.save! } },
  "[:at] = v" => -> { saved.().tap { |s| s[:at] = 3; s.save! } },
  "write_attribute(:at, v)" => -> { saved.().tap { _1.write_attribute(:at, 3); _1.save! } },
  "assign_attributes(at: v)" => -> { saved.().tap { _1.assign_attributes(at: 3); _1.save! } },
  "update!(at: v)" => -> { saved.().tap { _1.update!(at: 3) } },
  "update_attribute(:at, v)" => -> { saved.().tap { _1.update_attribute(:at, 3) } },
  "update_columns(at: v)" => -> { saved.().tap { _1.update_columns(at: 3) } },
  "touch(:at, time: v)" => -> { saved.().tap { _1.touch(:at, time: 3) } },
  "increment(:on), from nil" => -> { Slot.new.tap { _1.increment(:on); _1.at = _1.on; _1.save! } },
  "Slot.update_all(at: v)" => -> { saved.().tap { |s| Slot.where(id: s.id).update_all(at: 3) }.reload },
  "Slot.insert_all([{at: v}])" => -> { Slot.insert_all([{ at: 3, name: "i1" }]); Slot.find_by!(name: "i1") },
  "Slot.upsert_all([{at: v}])" => -> { Slot.upsert_all([{ at: 3, name: "u1" }], unique_by: :name); Slot.find_by!(name: "u1") },
  "room.slots.build(at: v)" => -> { Room.create!.slots.build(at: 3) }
}.freeze

# The name stands in a call that reads, or in a declaration.
READING = {
  "where(at: v).new" => -> { Slot.where(at: 3).new },
  "where(at: [v]).new" => -> { Slot.where(at: [3]).new },
  "where(at: v..v).new" => -> { Slot.where(at: 3..3).new },
  "where(at: v..w).new" => -> { Slot.where(at: 3..4).new },
  "rewhere(at: v).new" => -> { Slot.rewhere(at: 3).new },
  "where(at: v).merge, then new" => -> { Slot.all.merge(Slot.where(at: 3)).new },
  "where(\"at = 3\").new, SQL as text" => -> { Slot.where("at = 3").new },
  "a scope with where(at: v), then create!" => -> { Slot.at_three.create! },
  "default_scope { where(at: v) }, then new" => -> { ScopedSlot.new },
  "find_or_create_by!(at: v)" => -> { Slot.where(name: "f").find_or_create_by!(at: 3) },
  "find_or_initialize_by(at: v)" => -> { Slot.where(name: "g").find_or_initialize_by(at: 3) },
  "create_with(at: v).new" => -> { Slot.create_with(at: 3).new },
  "attribute :at, default: v" => -> { DefaultSlot.new },
  "normalizes :at, with: a block that gives a number" => -> { NormalSlot.new(at: time) }
}.freeze

# The name stands in no Ruby text.
UNSPELLED = {
  "new(hash)" => -> { Slot.new(text) },
  "attributes = hash" => -> { Slot.new.tap { _1.attributes = text } },
  "from_json(text)" => -> { Slot.new.from_json('{"at": 3}') },
  "public_send(\"\#{key}=\", v)" => -> { Slot.new.tap { |s| text.each { |k, v| s.public_send("#{k}=", v) } } },
  "[key] = v" => -> { Slot.new.tap { |s| text.each { |k, v| s[k] = v } } },
  "where(hash).new" => -> { Slot.where(text).new },
  "Room.new(slots_attributes: [hash])" => -> { Room.new(slots_attributes: [text]).slots.first },
  "insert_all(rows)" => -> { Slot.insert_all([text.merge("name" => "i2")]); Slot.find_by!(name: "i2") },
  "a fixture or YAML file" => -> { Slot.new(YAML.load("at: 3")) },
  "a row that SQL wrote" => -> { saved.().tap { |s| connection.execute("UPDATE slots SET at = 3 WHERE id = #{s.id}") }.reload }
}.freeze

{ "spelled in a write" => SPELLED, "spelled in a read or a declaration" => READING, "not spelled" => UNSPELLED }.each do |title, rows|
  puts "== #{title}"
  rows.each do |name, run|
    record = run.call
    first = record.at
    record.save! if record.new_record?
    again = record.class.unscoped.find(record.id).at
    puts format("%-52s %-10s loaded again %s", name, first.is_a?(Time) || first.nil? ? "a time" : first.inspect, again.is_a?(Time) || again.nil? ? "a time" : again.inspect)
  rescue StandardError => e
    puts format("%-52s raises %s: %s", name, e.class, e.message[0, 90])
  end
end
connection.drop_table(:slots)
connection.drop_table(:rooms)
