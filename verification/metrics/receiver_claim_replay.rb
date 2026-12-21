# frozen_string_literal: true

require "sqlite3"
require "tmpdir"
require_relative "../lean/selector_replay"

def claim(db)
  db.transaction
  db.execute("INSERT INTO receipts VALUES (1) ON CONFLICT(id) DO NOTHING")
  if db.changes == 1
    db.execute("INSERT INTO effects VALUES (1)")
    :held
  else
    db.rollback
    :duplicate
  end
rescue SQLite3::BusyException
  db.rollback if db.transaction_active?
  :busy
end

lines = ["import Outbox", "open Sigfactory.Outbox"]
Dir.mktmpdir do |dir|
  path = File.join(dir, "receiver.sqlite3")
  SQLite3::Database.open(path) do |a|
    a.execute("PRAGMA journal_mode=WAL")
    a.execute("CREATE TABLE receipts (id INTEGER PRIMARY KEY)")
    a.execute("CREATE TABLE effects (id INTEGER)")
    SQLite3::Database.open(path) do |b|
      [false, true].repeated_permutation(4) do |swap, commit, retry_claim, retry_commit|
        next if retry_commit && (commit || !retry_claim)
        a.execute("DELETE FROM receipts")
        a.execute("DELETE FROM effects")
        first, second = swap ? [b, a] : [a, b]
        events = [".claim 1", ".claim 2"]
        raise unless claim(first) == :held
        raise unless claim(second) == :busy
        raise unless second.get_first_value("SELECT COUNT(*) FROM effects").zero?
        commit ? first.commit : first.rollback
        events << ".finish 1 #{commit}"
        if retry_claim
          events << ".claim 2"
          status = claim(second)
          raise unless status == (commit ? :duplicate : :held)
          if status == :held
            retry_commit ? second.commit : second.rollback
            events << ".finish 2 #{retry_commit}"
          end
        end
        seen = a.get_first_value("SELECT COUNT(*) FROM receipts") == 1
        count = a.get_first_value("SELECT COUNT(*) FROM effects")
        lines << "#guard decide ([#{events.join(",")}].foldl advance initialRace = ⟨none,⟨#{seen},#{count}⟩⟩)"
      end
    end
  end
end
SelectorReplay.verify(lines)
puts "#{lines.size - 2} overlapping connection comparisons"
