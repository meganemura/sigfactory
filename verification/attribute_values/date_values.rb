# frozen_string_literal: true

# What a date, a datetime, and a time attribute hand back for a value of
# each kind, on a model with Rails' time zones, on one that skips them, and
# on a form. Run it in an app with a database it may add a table to:
#
#   bin/rails runner date_values.rb

ActiveRecord::Schema.verbose = false
ActiveRecord::Base.connection.create_table(:slots, force: true) { |t| t.date :on; t.datetime :at; t.time :clock; t.timestamps }
class Slot < ApplicationRecord; end
class RawSlot < ApplicationRecord; self.table_name = "slots"; self.skip_time_zone_conversion_for_attributes = [:at]; end
class Form; include ActiveModel::Model; include ActiveModel::Attributes; attribute :at, :datetime; attribute :on, :date; end
require "ostruct"
values = { "3" => 3, "1.5" => 1.5, "true" => true, "\"2024-01-02\"" => "2024-01-02", "\"x\"" => "x", "[3]" => [3], "[\"2024-01-02\"]" => ["2024-01-02"], "{a: 1}" => { "a" => 1 }, "{1=>..}" => { 1 => 2024, 2 => 1, 3 => 2 }, "{3=>..}" => { 1 => 2024 }, ":a" => :a, "Date" => Date.new(2024, 1, 2), "Time" => Time.now, "DateTime" => DateTime.now, "Infinity" => Float::INFINITY, "Object" => Object.new, "Range" => (1..2), "Duration" => 1.day, "OpenStruct" => OpenStruct.new(a: 1), "BigDecimal NaN" => BigDecimal("NaN"), "1r" => 1r }
row = ->(made, name) { values.map { |k, v| r = (made.new(name => v).public_send(name) rescue "raises #{$!.class}"); [k, r.nil? ? "nil" : r.is_a?(String) && r.start_with?("raises") ? r : r.class.to_s] } }
{ "at" => Slot, "clock" => Slot, "on" => Slot }.each { |n, k| puts "#{k}##{n}: #{row.(k, n).map { _1.join("->") }.join(", ")}" }
puts "RawSlot#at: #{row.(RawSlot, "at").map { _1.join("->") }.join(", ")}"
puts "Form#at: #{row.(Form, "at").map { _1.join("->") }.join(", ")}"
puts Slot.type_for_attribute("at").class, Slot.type_for_attribute("clock").class, Slot.type_for_attribute("created_at").class, Slot.time_zone_aware_types.inspect
s = Slot.create!(on: 3) rescue p($!.class, $!.message[0,80]); p s&.on, (s.reload.on rescue $!.class)
ActiveRecord::Base.connection.drop_table(:slots)
