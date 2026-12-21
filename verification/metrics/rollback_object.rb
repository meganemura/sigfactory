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

  def version(record)
    record ? "(some ⟨#{Integer(record.generation)}, #{Integer(record.marker)}⟩)" : "none"
  end

  # Deterministic interleavings in an isolated table. Reuse is explicit.
  def reloads(lines)
    ns = "Sigfactory.RollbackObject"
    [false,true].product(%i[keep remove same_payload different_payload]).each do |undo, change|
      RollbackTrial.delete_all
      record = RollbackTrial.new
      RollbackTrial.transaction do
        RollbackTrial.count
        RollbackTrial.transaction(requires_new: true) do
          record.update!(marker: 2, generation: 1)
          raise ActiveRecord::Rollback if undo
        end
      end
      key = Integer(record.id)
      raise unless record.persisted? && record.generation == 1
      before = RollbackTrial.exists?(key)
      raise unless before == !undo
      RollbackTrial.delete_all unless change == :keep
      if %i[same_payload different_payload].include?(change)
        RollbackTrial.insert_all!([{id: key, generation: 2, marker: change == :same_payload ? 2 : 3}])
      end
      after = RollbackTrial.find_by(id: key)
      guarded = RollbackTrial.find_by(id: key, generation: 1)
      begin
        raise unless record.reload.equal?(record)
        loaded = record
      rescue ActiveRecord::RecordNotFound
        raise unless record.persisted? && record.id == key && record.generation == 1 && record.marker == 2
        loaded = nil
      end
      lines << "#guard (#{version(after)} : Option #{ns}.Version) == #{version(loaded)}"
      lines << "#guard #{ns}.guardedRead 1 #{version(after)} == #{version(guarded)}"
      lines << "#guard (#{before} && !(#{ns}.guardedRead 1 #{version(after)}).isSome) == #{before && (!loaded || loaded.generation != 1)}"
    end
  end

  def writes(lines)
    ns = "Sigfactory.RollbackObject"
    [:same, :edited, :deleted, :replaced].product([2, 3, 4]).each do |change, desired|
      [false, true].each do |guard|
        RollbackTrial.delete_all
        original = RollbackTrial.create!(marker: 2, generation: 1)
        key = original.id
        token = original.generation
        raise unless RollbackTrial.exists?(id: key, generation: token)
        case change
        when :edited
          RollbackTrial.where(id: key).update_all(marker: 3)
        when :deleted, :replaced
          RollbackTrial.delete_all
          RollbackTrial.insert_all!([{id: key, generation: 2, marker: 2}]) if change == :replaced
        end
        before = RollbackTrial.find_by(id: key)
        query = RollbackTrial.where(id: key)
        query = query.where(generation: token) if guard
        count = query.update_all(marker: desired)
        after = RollbackTrial.find_by(id: key)
        expected = opt(guard ? token : nil)
        lines << "#guard #{ns}.writeAt #{expected} #{desired} #{version(before)} == ⟨#{Integer(count)}, #{version(after)}⟩"
      end
    end
  end

  def compare(config, lines)
    RollbackTrial.establish_connection(config)
    RollbackTrial.connection.create_table(:rollback_trials) do |t|
      t.integer :marker, null: false
      t.integer :generation
    end
    RollbackTrial.reset_column_information
    identities(lines)
    reloads(lines)
    writes(lines)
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
