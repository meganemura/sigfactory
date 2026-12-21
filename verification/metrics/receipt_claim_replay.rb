# frozen_string_literal: true

require "sqlite3"
require "tmpdir"
require_relative "../lean/selector_replay"

def insert_and_apply(db, trust, absent)
  inserted = db.get_first_value("INSERT INTO receipts VALUES (1) ON CONFLICT(id) DO NOTHING RETURNING id") == 1
  db.execute("UPDATE tally SET value = value + 1") if (trust ? absent : inserted)
  inserted
end

lines = ["import ReceiptClaim", "open Sigfactory.ReceiptClaim"]
duplicates = 0
[false, true].repeated_permutation(3) do |trust, first, second|
  Dir.mktmpdir do |dir|
    path = File.join(dir, "claims.db")
    a = SQLite3::Database.new(path)
    b = SQLite3::Database.new(path)
    begin
      a.execute_batch("CREATE TABLE receipts(id INTEGER PRIMARY KEY);
                       CREATE TABLE tally(value INTEGER NOT NULL);
                       INSERT INTO tally VALUES (0);")
      absent = [a, b].map { |db| db.get_first_value("SELECT COUNT(*) FROM receipts").zero? }
      raise unless absent.all?
      a.execute("BEGIN IMMEDIATE")
      raise unless insert_and_apply(a, trust, absent.first)
      begin
        b.execute("BEGIN IMMEDIATE")
        raise "expected contention"
      rescue SQLite3::BusyException
        # The writer is still active. Neither success nor duplicate is known.
      end
      a.execute(first ? "COMMIT" : "ROLLBACK")
      b.execute("BEGIN IMMEDIATE")
      raise unless insert_and_apply(b, trust, absent.last) == !first
      b.execute(second ? "COMMIT" : "ROLLBACK")
      recorded = a.get_first_value("SELECT COUNT(*) FROM receipts") == 1
      total = a.get_first_value("SELECT value FROM tally")
      duplicates += 1 if total == 2
      lines << "#guard race #{trust} #{first} #{second} == (#{recorded}, #{total})"
    ensure
      b.close
      a.close
    end
  end
end
SelectorReplay.verify(lines)
puts "Two-connection schedules: #{lines.size - 2}, duplicate applications: #{duplicates}"
