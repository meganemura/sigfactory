# frozen_string_literal: true

require "active_record"
require "sqlite3"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
db = ActiveRecord::Base.connection
db.create_table(:entries) do |t|
  t.integer :score, null: false
  t.integer :applications, default: 0, null: false
end
db.create_table(:markers) { |t| t.integer :entry_id, null: false, index: {unique: true} }
class Entry < ActiveRecord::Base; end
class Marker < ActiveRecord::Base; end

lines = ["import ReceiptClaim", "open Sigfactory.ReceiptClaim Sigfactory.SavePredicate"]
counts = Hash.new(0)
[false, true].repeated_permutation(5) do |outer, separate, abort_inner, data_in, marker_in|
  [:add, :double].each do |op|
    id = Entry.create!(score: 1).id
    mark = -> { Marker.create!(entry_id: id) }
    apply = lambda do
      row = Entry.find(id)
      row.update!(score: row.score + 1, applications: row.applications + 1)
    end
    Entry.transaction do
      mark.call unless marker_in
      apply.call unless data_in
      Entry.transaction(requires_new: separate) do
        mark.call if marker_in
        apply.call if data_in
        raise ActiveRecord::Rollback if abort_inner
      end
      raise ActiveRecord::Rollback unless outer
    end
    written = Entry.find(id).applications == 1
    recorded = Marker.exists?(entry_id: id)
    args = "#{outer} #{separate} #{abort_inner}"
    lines << "#guard survives #{args} #{data_in} == #{written}"
    lines << "#guard survives #{args} #{marker_in} == #{recorded}"

    writer = Entry.find(id)
    writer.update!(score: op == :add ? writer.score + 3 : writer.score * 2)
    Entry.transaction do
      next if Marker.exists?(entry_id: id)
      mark.call
      apply.call
    end
    result = Entry.find(id)
    counts[result.applications] += 1
    term = op == :add ? "(fun x => x + 3)" : "(fun x => x * 2)"
    lines << "#guard (let r := recover Nat.succ #{term} 1 #{written} #{recorded}; " \
             "(r.value, r.applications)) == (#{result.score}, #{result.applications})"
  end
end
# General path replay.
# Three levels. Each explicit Rollback occurs after the nested block
# returns, so both writes have executed before any rollback.
splits = 0
[false, true].repeated_permutation(5) do |s1, s2, r0, r1, r2|
  savepoints = [true, s1, s2]
  rollback = [r0, r1, r2]
  [0, 1, 2].repeated_permutation(2) do |data_level, marker_level|
    id = Entry.create!(score: 1).id
    visit = lambda do |level|
      Entry.transaction(requires_new: savepoints[level]) do
        Marker.create!(entry_id: id) if level == marker_level
        Entry.find(id).update!(score: 2) if level == data_level
        visit.call(level + 1) if level < 2
        raise ActiveRecord::Rollback if rollback[level]
      end
    end
    visit.call(0)
    written = Entry.find(id).score == 2
    recorded = Marker.exists?(entry_id: id)
    splits += 1 if written != recorded
    [[data_level, written], [marker_level, recorded]].each do |level, survived|
      path = (0..level).select { savepoints[_1] }
      lines << "#guard retained (fun i => (#{rollback} : List Bool)[i]?.getD false) #{path} == #{survived}"
    end
  end
end
puts "Three-level splits: #{splits}/288"
class GapError < StandardError; end

def run_pair(first, second, separate, gap)
  Entry.transaction(requires_new: separate) do
    first.call
    begin
      case gap
      when :earlyReturn then return
      when :earlyNext then next
      when :earlyBreak then break
      when :rollback then raise ActiveRecord::Rollback
      when :caughtInside, :caughtOutside, :escapes then raise GapError
      end
      second.call
    rescue GapError
      raise unless gap == :caughtInside
    end
  end
end

splits_by_exit = Hash.new(0)
%i[normal earlyReturn earlyNext earlyBreak rollback caughtInside caughtOutside escapes].each do |gap|
  [true, false].repeated_permutation(3) do |outer, separate, data_first|
    id = Entry.create!(score: 1).id
    actions = [-> { Entry.find(id).update!(score: 2) }, -> { Marker.create!(entry_id: id) }]
    actions.reverse! unless data_first
    begin
      Entry.transaction do
        begin
          run_pair(*actions, separate, gap)
        rescue GapError
          raise unless gap == :caughtOutside
        end
        raise ActiveRecord::Rollback unless outer
      end
    rescue GapError
      raise unless gap == :escapes
    end
    written = Entry.find(id).score == 2
    recorded = Marker.exists?(entry_id: id)
    splits_by_exit[gap] += 1 if written != recorded
    lines << "#guard pairAtExit #{outer} #{separate} #{data_first} .#{gap} == (#{written}, #{recorded})"
  end
end
puts "Split exits across 64 controls: #{splits_by_exit.inspect}"
SelectorReplay.verify(lines.uniq)
puts "Applications after retry: #{counts.inspect}"
