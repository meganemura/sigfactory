# frozen_string_literal: true

require "active_record"
require_relative "../lean/selector_replay"

class RollbackTrial < ActiveRecord::Base
  attr_reader :restoration

  private

  def restore_transaction_record_state(force_restore_state = false)
    @restoration = [@_start_transaction_state.fetch(:level), force_restore_state]
    super
  end
end

module RollbackObject
  extend self

  def opt(value)
    value.nil? ? "none" : "(some #{Integer(value)})"
  end

  def identities(lines)
    ns = "Sigfactory.RollbackObject"
    missing = 0
    [false, true].repeated_permutation(4) do |update, full, undo, edit|
      RollbackTrial.delete_all
      r = RollbackTrial.new
      key = nil
      action = lambda do
        if update
          r.update!(marker: 2)
        else
          r.marker = 2
          r.save!
        end
        key = Integer(r.id)
        raise ActiveRecord::Rollback if undo
      end
      RollbackTrial.transaction do
        if full
          action.call
        else
          RollbackTrial.count
          RollbackTrial.transaction(requires_new: true) { action.call }
        end
      end
      if undo
        depth, forced = r.restoration
        raise unless forced == full
        lines << "#guard #{ns}.level #{update} == #{Integer(depth)}"
      end
      state = "(#{ns}.identityAfter #{key} (#{ns}.level #{update}) #{full} #{undo})"
      lines << "#guard #{state} == ⟨#{RollbackTrial.exists?(key)}, #{r.persisted?}, #{opt(r.id)}⟩"
      r.marker = 3 if edit
      current = Integer(r.marker)
      snapshot = "(#{ns}.finish none 2 #{current} #{undo} (#{ns}.restores #{full} (#{ns}.level #{update})))"
      lines << "#guard #{snapshot}.baseline == #{opt(r.marker_in_database)}"
      raise unless r.save! == true
      rows = RollbackTrial.pluck(:id, :marker)
      raise unless rows.empty? || (rows.one? && rows.first.first == r.id)
      missing += 1 if rows.empty?
      lines << "#guard #{ns}.retryWithIdentity #{state} #{snapshot} == #{opt(rows.dig(0, 1))}"
    end
    puts "Missing after retry #{missing}/16"
  end

  def compare(config, lines)
    RollbackTrial.establish_connection(config)
    RollbackTrial.connection.create_table(:rollback_trials) { |t| t.integer :marker, null: false }
    RollbackTrial.reset_column_information
    identities(lines)
    mismatches = 0
    [false,true].product(%i[solo nested repeated], [false,true], [1,2,3,4]).each do |existing, scope, undo, current|
      RollbackTrial.delete_all
      r = existing ? RollbackTrial.create!(marker: 1) : RollbackTrial.new
      prior = existing ? 1 : nil
      action = lambda do
        r.marker = 2
        r.save!
        r.marker = current
        raise ActiveRecord::Rollback if undo
      end
      RollbackTrial.transaction do
        if scope == :solo
          action.call
        else
          RollbackTrial.count
          if scope == :repeated
            r.marker = 4
            r.save!
            prior = 4
          end
          RollbackTrial.transaction(requires_new: true) { action.call }
        end
      end
      rows = RollbackTrial.pluck(:id, :marker)
      raise [existing,scope,undo,current,rows,r.id,r.persisted?].inspect unless rows.size <= 1 && rows.dig(0, 0) == r.id && r.persisted? == rows.one?
      term = "(Sigfactory.RollbackObject.finish #{opt(prior)} 2 #{current} #{undo} #{scope != :repeated})"
      lines << "#guard #{term} == ⟨#{opt(rows.dig(0, 1))}, #{opt(r.marker_in_database)}, #{Integer(r.marker)}⟩"
      lines << "#guard Sigfactory.RollbackObject.dirty #{term} == #{r.changed?}"
      r.save!
      saved = RollbackTrial.find(r.id).marker
      mismatches += 1 unless saved == current
      lines << "#guard Sigfactory.RollbackObject.retry #{term} == #{opt(saved)}"
    end
    puts "#{config.fetch(:adapter)} mismatches after retry #{mismatches}/48"
  ensure
    RollbackTrial.connection_pool.disconnect!
  end
end

if __FILE__ == $PROGRAM_NAME
  lines = ["import RollbackObject"]
  RollbackObject.compare({adapter: "sqlite3", database: ":memory:"}, lines)
  SelectorReplay.verify(lines)
end
