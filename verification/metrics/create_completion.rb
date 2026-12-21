# frozen_string_literal: true

require "active_record"
require_relative "../lean/selector_replay"

class CompletionTrial < ActiveRecord::Base
  attr_accessor :mode
  after_create :finish

  def finish
    self.class.insert_all!([{marker: 2}])
    case mode
    when :abort then throw :abort
    when :rollback then raise ActiveRecord::Rollback
    when :error then raise ArgumentError, "trial"
    else mode
    end
  end
end

module CreateCompletion
  extend self

  def attempt(record, scope)
    result = if %i[nested guarded].include?(scope)
      CompletionTrial.transaction(requires_new: true) do
        value = record.save!
        raise ActiveRecord::Rollback if scope == :guarded && value.nil?
        value
      end
    else
      record.save!
    end
    {true => :success, nil => :nilResult}.fetch(result)
  end

  def capture
    yield
  rescue UncaughtThrowError => e
    raise unless e.tag == :abort
    :uncaught
  rescue ArgumentError => e
    raise unless e.message == "trial"
    :raised
  end

  def at(site, here, &block)
    site == here ? capture(&block) : yield
  end

  def relocation(modes, lines)
    %i[inside between outside].product(modes.keys).each do |site, mode|
      CompletionTrial.delete_all
      record = CompletionTrial.new(marker: 1, mode: mode)
      reply = at(site, :outside) do
        CompletionTrial.transaction do
          CompletionTrial.insert_all!([{marker: 0}])
          at(site, :between) do
            CompletionTrial.transaction(requires_new: true) do
              at(site, :inside) { attempt(record, :joined) }
            end
          end
        end
      end
      rows = CompletionTrial.order(:marker).pluck(:marker)
      prior = rows.first == 0
      rows.shift if prior
      written = {[] => false, [1,2] => true}.fetch(rows)
      lines << "#guard trace .#{site} (.#{modes.fetch(mode)}) == ⟨.#{reply}, #{prior}, #{written}⟩"
    end
  end

  def compare(config, lines)
    CompletionTrial.establish_connection(config)
    CompletionTrial.connection.create_table(:completion_trials) { |t| t.integer :marker }
    CompletionTrial.reset_column_information
    modes = {true => "normal 0", false => "normal 1", nil => "normal 2",
             abort: "abort", rollback: "rollback", error: "error"}
    %i[solo joined nested guarded].product(modes.keys).each do |scope, mode|
      CompletionTrial.delete_all
      record = CompletionTrial.new(marker: 1, mode: mode)
      reply = if scope == :solo
        capture { attempt(record, scope) }
      else
        CompletionTrial.transaction do
          CompletionTrial.insert_all!([{marker: 0}])
          capture { attempt(record, scope) }
        end
      end
      rows = CompletionTrial.order(:marker).pluck(:marker)
      raise unless scope == :solo || rows.shift == 0
      kept = {[] => false, [1,2] => true}.fetch(rows)
      lines << "#guard observe .#{scope} (.#{modes.fetch(mode)}) == ⟨.#{reply}, #{kept}⟩"
    end
    relocation(modes, lines)
  ensure
    CompletionTrial.connection_pool.disconnect!
  end
end

if __FILE__ == $PROGRAM_NAME
  lines = ["import CreateCompletion", "open Sigfactory.CreateCompletion"]
  CreateCompletion.compare({adapter: "sqlite3", database: ":memory:"}, lines)
  SelectorReplay.verify(lines)
end
