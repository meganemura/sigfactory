# The same readers where nothing writes past them: each type is written,
# and holds the value a run gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/clock_probe.rb" => "class ClockProbe\n  def zone = Time.zone\n\n  def current = Time.current\n\n  def now = Time.zone.now\nend\n",
    "app/models/table_probe.rb" => "class TableProbe < ApplicationRecord\n  self.table_name = \"orders\"\n\n  def self.table = arel_table\n\n  def self.built = all.arel\n\n  def self.held = connection\nend\n"
  }
}.freeze
CASES = [
  ["Time.zone", nil, "Instance[%w[ActiveSupport::TimeZone Object]]", "ClockProbe#zone"],
  ["Time.current", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "ClockProbe#current"],
  ["Time.zone.now", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "ClockProbe#now"],
  ["arel_table", nil, "Instance[%w[Arel::Table Object]]", "TableProbe.table"],
  ["arel", nil, "Instance[%w[Arel::SelectManager Arel::TreeManager Object]]", "TableProbe.built"],
  ["connection", nil, "Instance[%w[ActiveRecord::ConnectionAdapters::SQLite3Adapter ActiveRecord::ConnectionAdapters::AbstractAdapter Object]]", "TableProbe.held"]
].freeze
