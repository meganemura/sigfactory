# frozen_string_literal: true

# Standalone synthetic replay only.
require "active_record"
require "sqlite3"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:items) { |t| t.boolean :flag }
class Item < ActiveRecord::Base
end
class ChangedGetter < Item
  def flag = true
end
class ChangedQuery < Item
  def flag? = false
end

lines = ["import BooleanQuery", "open Sigfactory.BooleanQuery"]
[Item, ChangedGetter].each do |klass|
  [nil, false, true].each do |cell|
    row = klass.create!(flag: cell).reload
    raise unless row[:flag] == cell
    raise unless row.method(:flag?).owner == klass.send(:generated_attribute_methods)
    getter = row.flag
    raise unless getter == (klass == Item ? cell : true)
    observed = row.flag?
    raise unless [true, false].include?(observed)
    term = getter.nil? ? "none" : "(some #{getter})"
    lines << "#guard query #{term} == #{observed}"
  end
end
override = ChangedQuery.new(flag: true)
raise unless override.flag && override.flag? == false && override.method(:flag?).owner == ChangedQuery
SelectorReplay.verify(lines)

require_relative "boolean_query_dispatch"
probe = BooleanQueryDispatch
[nil, false, true].each do |cell|
  row = Item.create!(flag: cell).reload
  raise unless probe.trace(row) == probe::PATH
  base = probe.snapshot(row)
  raise unless probe.valid?(row, base)
  row.define_singleton_method(:unrelated) { nil }
  raise unless probe.valid?(row, base)
  row.define_singleton_method(:query_cast_attribute) { |*, **| true }
  raise if probe.valid?(row, base)
end

probe::PATH.each do |name|
  row = Item.new(flag: false)
  base = probe.snapshot(row)
  row.define_singleton_method(name) { |*, **| true }
  raise if probe.valid?(row, base)
end

row = Item.new(flag: false)
before = probe.snapshot(row)
row.singleton_class.class_eval { private :flag }
raise if probe.valid?(row, before)

row = Item.new(flag: false)
before = probe.snapshot(row)
generated = row.method(:flag).owner
generated.module_eval { define_method(:flag) { true } }
raise unless row.method(:flag).owner == generated && row.flag?
raise if probe.valid?(row, before)
