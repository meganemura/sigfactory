# frozen_string_literal: true

require "sqlite3"
require "tmpdir"
require_relative "../lean/selector_replay"

lines = ["import Outbox", "open Sigfactory.Outbox"]
Dir.mktmpdir do |dir|
  path = File.join(dir, "app.sqlite3")
  SQLite3::Database.open(path) do |db|
    db.execute("CREATE TABLE records (id INTEGER PRIMARY KEY)")
    db.execute("CREATE TABLE pending (id INTEGER PRIMARY KEY)")
  end
  SQLite3::Database.open(File.join(dir, "queue.sqlite3")) do |queue|
    queue.execute("CREATE TABLE accepted (id INTEGER)")
    scripts = (0..3).flat_map { |n| %w[before afterAccept marked].repeated_permutation(n).to_a }
    scripts.product([false, true]).each do |events, commit|
      queue.execute("DELETE FROM accepted")
      SQLite3::Database.open(path) do |db|
        db.execute("DELETE FROM pending")
        db.execute("DELETE FROM records")
        db.transaction
        db.execute("INSERT INTO records VALUES (1)")
        db.execute("INSERT INTO pending VALUES (1)")
        commit ? db.commit : db.rollback
      end

      events.each do |event|
        SQLite3::Database.open(path) do |db|
          db.transaction
          next unless db.get_first_value("SELECT id FROM pending")
          next if event == "before"
          queue.execute("INSERT INTO accepted VALUES (1)")
          db.execute("DELETE FROM pending")
          db.commit if event == "marked"
          # Closing the connection rolls back any uncommitted deletion.
        end
      end

      SQLite3::Database.open(path) do |db|
        stored = db.get_first_value("SELECT COUNT(*) FROM records") == 1
        pending = db.get_first_value("SELECT COUNT(*) FROM pending") == 1
        accepted = queue.get_first_value("SELECT COUNT(*) FROM accepted")
        steps = events.map { |e| ".#{e}" }.join(",")
        lines << "#guard decide (run #{commit} [#{steps}] = ⟨#{stored},#{pending},#{accepted}⟩)"
      end
    end
  end
end
SelectorReplay.verify(lines)
puts "#{lines.length - 2} outbox comparisons"
