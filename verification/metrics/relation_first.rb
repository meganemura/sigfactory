# frozen_string_literal: true

require "active_record"
require_relative "../lean/selector_replay"

class FirstTrial < ActiveRecord::Base
end

module RelationFirst
  extend self

  def first(scope)
    scope.first!
  rescue ActiveRecord::RecordNotFound
    nil
  end

  def opt(marker)
    marker.nil? ? "none" : "(some #{Integer(marker)})"
  end

  def third_reads(lines)
    [false,true].product([nil,1], [nil,2]).each do |reload, db, later|
      FirstTrial.delete_all
      FirstTrial.create!(marker: 0)
      scope = FirstTrial.order(:id)
      scope.first!
      FirstTrial.delete_all
      FirstTrial.create!(marker: db) if db
      reload ? scope.reload : scope.reset
      raise unless first(scope)&.marker == db && !!scope.loaded? == reload
      FirstTrial.delete_all
      FirstTrial.create!(marker: later) if later
      actual = first(scope)
      lines << "#guard (Sigfactory.RelationFirst.third #{reload} #{opt(db)} #{opt(later)}).marker == #{opt(actual&.marker)}"
    end
  end

  def observe(scope, original, action = :reuse)
    selects = 0
    counter = lambda do |*args|
      payload = args.last
      next unless payload[:sql].match?(/\ASELECT .*first_trials/i)
      raise if payload[:cached]
      selects += 1
    end
    result = ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
      scope.public_send(action) unless action == :reuse
      first(scope)
    end
    same = !original.nil? && original.equal?(result)
    [result, selects, same]
  end

  def invalidation(lines)
    changes = %i[updateAll deleteAll insertAll createBang]
    [false,true].product([nil,1], [:alias, :copy, :fresh], changes).each do |loaded, memo, via, op|
      FirstTrial.delete_all
      FirstTrial.create!(marker: memo) if memo
      reader = FirstTrial.order(:id)
      reader.load if loaded
      original = first(reader)
      writer = case via
      when :alias then reader
      when :copy then reader.dup
      when :fresh then FirstTrial.order(:id)
      end
      raise unless reader.to_sql == writer.to_sql && reader.equal?(writer) == (via == :alias)
      case op
      when :updateAll then writer.update_all(marker: 2)
      when :deleteAll then writer.delete_all
      when :insertAll then writer.insert_all([{marker: 2}])
      when :createBang then writer.create!(marker: 2)
      end
      db = FirstTrial.order(:id).pick(:marker)
      result, selects, same = observe(reader, original)
      event = "⟨#{reader.equal?(writer) ? 0 : 1}, .#{op}⟩"
      lines << "#guard Sigfactory.RelationFirst.afterWrites 0 #{loaded} #{opt(memo)} #{opt(db)} [#{event}] == ⟨#{opt(result&.marker)}, #{selects}, #{same}⟩"
    end
  end

  def rollback_reads(lines)
    phases = %i[failed resetOnly readFirst loadedFirst]
    [false,true].product(%i[insert update delete], phases).each do |loaded, op, phase|
      next if phase == :failed && op == :delete
      FirstTrial.delete_all
      db = op == :insert ? nil : 1
      transient = op == :delete ? nil : 2
      FirstTrial.create!(marker: db) if db
      reader = FirstTrial.order(:id)
      reader.load if loaded
      reference = first(reader)
      reference.marker = 3 if reference
      memo = reference&.marker
      begin
        FirstTrial.transaction do
          marker = phase == :failed ? nil : 2
          case op
          when :insert then reader.insert_all([{marker: marker}])
          when :update then reader.update_all(marker: marker)
          when :delete then reader.delete_all
          end
          raise "expected constraint failure" if phase == :failed
          raise unless FirstTrial.order(:id).pick(:marker) == transient
          if %i[readFirst loadedFirst].include?(phase)
            reader.load if phase == :loadedFirst
            reference = first(reader)
            raise unless reference&.marker == transient
          end
          raise ActiveRecord::Rollback
        end
      rescue ActiveRecord::NotNullViolation
        raise unless phase == :failed
      end
      raise unless FirstTrial.order(:id).pick(:marker) == db
      result, selects, same = observe(reader, reference)
      lines << "#guard Sigfactory.RelationFirst.afterUndo #{loaded} #{opt(memo)} #{opt(db)} #{opt(transient)} .#{phase} == ⟨#{opt(result&.marker)}, #{selects}, #{same}⟩"
    end
  end

  def retained_reads(lines)
    [nil, 1, 2].product([false, true], [:reset, :reload, :record]).each do |db, loaded, via|
      FirstTrial.delete_all
      FirstTrial.create!(marker: db) if db
      reader = FirstTrial.order(:id)
      kept = nil
      FirstTrial.transaction do
        if db
          reader.update_all(marker: 2)
        else
          reader.insert_all([{marker: 2}])
        end
        reader.load if loaded
        kept = reader.first!
        raise unless kept.marker == 2
        raise ActiveRecord::Rollback
      end
      raise unless FirstTrial.order(:id).pick(:marker) == db
      immediate = begin
        via == :record ? kept.reload : reader.public_send(via).first!
      rescue ActiveRecord::RecordNotFound
        nil
      end
      same_key = kept == immediate
      same_object = kept.equal?(immediate)
      again = first(reader)
      model = via == :record ? "viaRecord" : "viaRelation"
      result = [opt(immediate&.marker), Integer(kept.marker), opt(again&.marker), same_key, same_object]
      lines << "#guard Sigfactory.RelationFirst.#{model} 2 #{opt(db)} == ⟨#{result.join(",")}⟩"
    end
  end

  def compare(config, lines)
    FirstTrial.establish_connection(config)
    FirstTrial.connection.create_table(:first_trials) { |t| t.integer :marker, null: false }
    FirstTrial.reset_column_information
    stale = queried = 0
    FirstTrial.uncached do
      third_reads(lines)
      invalidation(lines)
      rollback_reads(lines)
      retained_reads(lines)
      [false,true].product([nil,1,3], [nil,1,2], %i[reuse load reset reload]).each do |loaded, memo, db, action|
        FirstTrial.delete_all
        FirstTrial.create!(marker: 1) if memo
        scope = FirstTrial.order(:id)
        scope.load if loaded
        original = first(scope)
        raise unless !!original == !!memo && !!scope.loaded? == loaded
        original.marker = memo if original
        if db.nil?
          FirstTrial.delete_all
        elsif memo
          FirstTrial.update_all(marker: db)
        else
          FirstTrial.create!(marker: db)
        end
        result, selects, same = observe(scope, original, action)
        if result&.marker != db
          stale += 1
          queried += 1 if selects.positive?
        end
        lines << "#guard Sigfactory.RelationFirst.second #{loaded} #{opt(memo)} #{opt(db)} .#{action} == ⟨#{opt(result&.marker)}, #{selects}, #{same}⟩"
      end
    end
    puts "#{config[:adapter]} first! stale #{stale}/72, including #{queried} with SELECT"
  ensure
    FirstTrial.connection_pool.disconnect!
  end
end

if __FILE__ == $PROGRAM_NAME
  lines = ["import RelationFirst"]
  RelationFirst.compare({adapter: "sqlite3", database: ":memory:"}, lines)
  SelectorReplay.verify(lines)
end
