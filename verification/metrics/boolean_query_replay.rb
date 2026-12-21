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
