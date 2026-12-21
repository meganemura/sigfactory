# frozen_string_literal: true

require "sqlite3"
require "tmpdir"
require_relative "../lean/selector_replay"

lines = ["import Outbox", "open Sigfactory.Outbox"]
Dir.mktmpdir do |dir|
  path = File.join(dir, "receiver.sqlite3")
  SQLite3::Database.open(path) do |db|
    db.execute("CREATE TABLE receipts (id INTEGER PRIMARY KEY)")
    db.execute("CREATE TABLE effects (id INTEGER)")
  end
  actions = {abort_receipt: [false, false], abort_effect: [false, false],
             commit: [true, true], receipt_only: [true, false], effect_only: [false, true]}
  choices = [1, 2].product(actions.keys)
  choices.repeated_permutation(2) do |prior|
    SQLite3::Database.open(path) do |db|
      db.execute("DELETE FROM receipts")
      db.execute("DELETE FROM effects")
    end
    events = prior + [[1, :commit]]
    steps = events.map do |id, action|
      SQLite3::Database.open(path) do |db|
        db.transaction
        next if db.get_first_value("SELECT id FROM receipts WHERE id = ?", [id])
        db.execute("INSERT INTO receipts VALUES (?)", [id]) unless action == :effect_only
        next if action == :abort_receipt
        db.execute("INSERT INTO effects VALUES (?)", [id]) unless action == :receipt_only
        next if action == :abort_effect
        db.commit
      end
      receipt, effect = actions.fetch(action)
      "⟨#{id},#{receipt},#{effect}⟩"
    end
    SQLite3::Database.open(path) do |db|
      [1, 2].each do |key|
        seen = !!db.get_first_value("SELECT id FROM receipts WHERE id = ?", [key])
        count = db.get_first_value("SELECT COUNT(*) FROM effects WHERE id = ?", [key])
        lines << "#guard decide (receive #{key} [#{steps.join(",")}] = ⟨#{seen},#{count}⟩)"
      end
    end
  end
end
SelectorReplay.verify(lines)
puts "#{lines.size - 2} receiver comparisons"
