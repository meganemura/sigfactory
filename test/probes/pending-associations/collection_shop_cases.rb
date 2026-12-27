# frozen_string_literal: true

# A collection keeps the records that were built into it, so what it gives
# from memory may be a record without an id.
KEPT = {
  "last!" => "rows.last!.id", "first!" => "rows.first!.id", "take!" => "rows.take!.id",
  "first of some" => "rows.first(1).fetch(0).id", "last of some" => "rows.last(1).fetch(0).id",
  "to_a" => "rows.to_a.fetch(-1).id", "records" => "rows.records.fetch(-1).id",
  "load" => "rows.load.last!.id", "fetch by index" => "rows.to_ary.fetch(-1).id",
  "each" => "seen = nil; rows.each { |row| seen = row.id }; seen",
  "map" => "rows.map { |row| row.id }.fetch(-1)", "map by name" => "rows.map(&:id).fetch(-1)",
  "select" => "rows.select { |row| row.id.nil? }.fetch(0).id",
  "sort_by" => "rows.sort_by { |row| row.sku.to_s }.fetch(0).id",
  "delete" => "(rows.delete(rows.last!) || []).fetch(0).id"
}.freeze
FILLS = {
  "build" => "rows.build", "new" => "rows.new", "a push" => "rows << LineItem.new",
  "an alias" => "same = rows; same.build", "a narrowed build" => "rows.where(quantity: 1).build",
  "a lookup that builds" => "rows.find_or_initialize_by(quantity: 5)", "a send" => "rows.public_send(:build)",
  "a block" => "rows.tap { |all| all.build }", "a method" => "fill(rows)", "a yield" => "lent(rows) { |all| all.build }",
  "a list" => "[rows].each { |one| one.build }", "an attribute" => "order.assign_attributes(line_items: [LineItem.new])"
}.freeze
BODIES = (KEPT.map { |name, read| [name, FILLS.fetch("build"), read] } +
  FILLS.map { |name, fill| [name, fill, "rows.last!.id"] }).freeze
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/kept_read.rb" => [
      "class KeptRead",
      *BODIES.map.with_index { |(_, fill, read), i| "  def self.read#{i}; order = Order.new; rows = order.line_items; #{fill}; #{read}; end" },
      "  def self.query; order = Order.first!; order.line_items.build; order.line_items.find_by!(quantity: 1).id; end",
      "  def self.narrowed; order = Order.first!; order.line_items.build; order.line_items.where(quantity: 1).first!.id; end",
      "  def self.fill(all) = all.build",
      "  def self.lent(all) = yield(all)",
      "  def self.untouched = Customer.first!.comments.first!.id",
      "end"
    ].join("\n")
  }
}.freeze
CASES = BODIES.each_with_index.map { |(name, fill, _), i| ["#{name} after #{fill}", nil, "nil", "KeptRead.read#{i}"] }.concat([
  ["a lookup in the database", nil, "1", "KeptRead.query"],
  ["a narrowed relation", nil, "1", "KeptRead.narrowed"],
  ["a collection nothing fills", nil, "1", "KeptRead.untouched"]
]).freeze
