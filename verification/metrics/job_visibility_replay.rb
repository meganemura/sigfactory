# frozen_string_literal: true

require "active_record"
require "tmpdir"
require_relative "../lean/selector_replay"

class VisibilityRow < ActiveRecord::Base
  validates :payload, numericality: {greater_than: 0}
end

class WorkerSnapshot < ActiveRecord::Base
  self.abstract_class = true
end

lines = ["import RestReceiver", "open Sigfactory.RestReceiver"]
Dir.mktmpdir do |dir|
  config = {adapter: "sqlite3", database: File.join(dir, "replay.sqlite3")}
  ActiveRecord::Base.establish_connection(config)
  WorkerSnapshot.establish_connection(config)
  writer = ActiveRecord::Base.connection
  reader = WorkerSnapshot.connection
  raise if writer.raw_connection.equal?(reader.raw_connection)
  raise unless writer.select_value("PRAGMA journal_mode=WAL") == "wal"
  writer.create_table(:visibility_rows) { |t| t.integer :payload }

  [false, true].repeated_permutation(3) do |existing, valid, commit|
    VisibilityRow.delete_all
    VisibilityRow.create!(id: 1, payload: 1) if existing
    row = existing ? VisibilityRow.find(1) : VisibilityRow.new(id: 1)
    row.payload = valid ? 2 : 0
    state = "⟨none, #{existing ? 'some 1' : 'none'}, some #{row.payload}⟩"
    observe = lambda do |committed, fresh|
      value = reader.select_value("SELECT payload FROM visibility_rows WHERE id = 1")
      result = value.nil? ? "none" : "some [#{Integer(value)}]"
      lines << "#guard reload (worker #{state} 1 #{valid} #{committed} #{fresh}) 1 == #{result}"
    end
    reader.raw_connection.transaction(:deferred) do
      writer.transaction do
        raise unless row.save == valid
        observe.call(false, true)
        raise ActiveRecord::Rollback unless commit
      end
      observe.call(commit, false)
    end
    observe.call(commit, true)
  end
ensure
  WorkerSnapshot.connection_pool.disconnect!
  ActiveRecord::Base.connection_pool.disconnect!
end
SelectorReplay.verify(lines)
puts "#{lines.length - 2} worker observations"
