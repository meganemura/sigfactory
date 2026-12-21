# frozen_string_literal: true

require "active_record"
require_relative "../lean/selector_replay"

class RevisionTrial < ActiveRecord::Base
end

module RevisionGuard
  extend self

  def compare(config, lines)
    RevisionTrial.establish_connection(config)
    RevisionTrial.connection.create_table(:revision_trials) do |t|
      t.integer :marker, null: false
      t.integer :generation, null: false
      t.integer :lock_version, null: false, default: 0
    end
    RevisionTrial.reset_column_information
    raise unless RevisionTrial.locking_enabled?
    edits = %i[write replace silent].product([2,3])
    histories = (0..2).flat_map { |n| edits.repeated_permutation(n).to_a }
    histories.product(%i[key marker revision both save]).each do |history, strategy|
      RevisionTrial.delete_all
      original = RevisionTrial.create!(marker: 2, generation: 1)
      scope = RevisionTrial.where(id: original.id)
      history.each do |kind, value|
        case kind
        when :write
          raise unless scope.update_all(marker: value) == 1
        when :silent
          raise unless RevisionTrial.find(original.id).update_columns(marker: value)
        when :replace
          generation = RevisionTrial.find(original.id).generation + 1
          scope.delete_all
          RevisionTrial.create!(id: original.id, marker: value, generation: generation)
        end
      end
      won = if strategy == :save
        begin
          original.update!(marker: 4)
        rescue ActiveRecord::StaleObjectError
          false
        end
      else
        query = case strategy
        when :key then scope
        when :marker then scope.where(marker: original.marker)
        when :revision then scope.where(lock_version: original.lock_version)
        when :both then scope.where(generation: original.generation, lock_version: original.lock_version)
        end
        {0 => false, 1 => true}.fetch(query.update_all(marker: 4))
      end
      actual = RevisionTrial.find(original.id)
      steps = history.map { |kind,v| ".#{kind} #{v}" }.join(",")
      guard = strategy == :save ? :revision : strategy
      row = "⟨⟨#{actual.generation}, #{actual.marker}⟩, #{actual.lock_version}⟩"
      lines << "#guard Sigfactory.RevisionGuard.attempt .#{guard} ⟨⟨1,2⟩,0⟩ [#{steps}] 4 == (#{won}, #{row})"
    end
  ensure
    RevisionTrial.connection_pool.disconnect!
  end
end

if __FILE__ == $PROGRAM_NAME
  lines = ["import RevisionGuard"]
  RevisionGuard.compare({adapter: "sqlite3", database: ":memory:"}, lines)
  SelectorReplay.verify(lines)
end
