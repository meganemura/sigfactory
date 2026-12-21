# frozen_string_literal: true

require "active_record"
require "sqlite3"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:items) { |t| t.bigint :owner_id, null: false }
class Item < ActiveRecord::Base
end
id = Item.create!(owner_id: 7).id

def observe(row, guarded)
  branch = begin
    result = guarded ? nil&.==(row.owner_id) : (nil == row.owner_id)
    result ? :yes : :no
  rescue ActiveModel::MissingAttributeError
    :missing
  end
  [branch, row.accessed_fields.include?("owner_id")]
end

[Item.select("id, NULL AS owner_id").find(id),
 Item.find(id).tap { |r| r.owner_id = nil; r.clear_changes_information }].each do |r|
  raise unless r.persisted? && !r.changed? && r.has_attribute?(:owner_id) && r.owner_id.nil?
end
lines = ["import AttributeRead", "open Sigfactory.AttributeRead",
         "def observed (r : Row) : Nat × Bool × Bool := " \
         "(match (read true r).exit with | .raises => 0 | .returns .nil_ => 1 | .returns _ => 2, " \
         "(read true r).state == 1, r.accessed)"]
counts = Hash.new(0)
initial = {
  "[.assign .null]" => -> { Item.new(owner_id: nil) },
  "[.loadBase 7]" => -> { Item.find(id) },
  "[.omit]" => -> { Item.select(:id).find(id) },
  "[.substitute .null]" => -> { Item.select("id, NULL AS owner_id").find(id) }
}
initial.each do |base, load|
  [:keep, :null, :number].product([false, true], [false, true]).each do |edit, access, clear|
    actions = []
    actions << ".assign .null" if edit == :null
    actions << ".assign (.number 9)" if edit == :number
    actions << ".access" if access
    actions << ".clearDirty" if clear
    pair = [false, true].map do |guarded|
      row = load.call
      raise if row.accessed_fields.include?("owner_id")
      row.owner_id = nil if edit == :null
      row.owner_id = 9 if edit == :number
      observe(row, false) if access
      row.clear_changes_information if clear
      observe(row, guarded)
    end
    code = {missing: 0, yes: 1, no: 2}.fetch(pair.first.first)
    lines << "#guard observed ((#{base} ++ [#{actions.join(", ")}] : List Edit).foldl update ⟨.null, false⟩) == " \
      "(#{code}, #{pair.first.last}, #{pair.last.last})"
    [true, false].each do |watch|
      equal = watch ? pair.first == pair.last : pair.first.first == pair.last.first
      counts[[watch, equal]] += 1
      lines << "#guard decide (let r := (#{base} ++ [#{actions.join(", ")}] : List Edit).foldl update ⟨.null, false⟩; " \
        "(present r.cell && (!#{watch} || r.accessed)) = #{equal})"
    end
  end
end
# Do not inspect accessed_fields before the lazy arm.
lines << "def fresh (m : Bool) (c : Cell) : Nat × Bool := " \
         "(match (firstRead m true c).exit with | .raises => 0 | .returns .nil_ => 1 | .returns _ => 2, " \
         "(firstRead m true c).state == 1)"
{".number 7" => Item.all, ".null" => Item.select("id, NULL AS owner_id"), ".missing" => Item.select(:id)}.each do |cell, relation|
# Prefix replay before observing either arm.
  [:lazy, :fields, :has].each do |probe|
    row = relation.find(id)
    row.accessed_fields if probe == :fields
    row.has_attribute?(:owner_id) if probe == :has
    branch, marked = observe(row, false)
    code = {missing: 0, yes: 1, no: 2}.fetch(branch)
    lines << "#guard fresh #{probe != :lazy} (#{cell}) == (#{code}, #{marked})"
  end
end
SelectorReplay.verify(lines)
puts counts.inspect
