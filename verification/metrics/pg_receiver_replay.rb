# frozen_string_literal: true

require "pg"
require "shellwords"
require "tmpdir"
require_relative "../lean/selector_replay"
require_relative "insert_guard"
require_relative "create_completion"
require_relative "rollback_object"
require_relative "revision_guard"
require_relative "relation_first"

def claim_sql(key)
  <<~SQL
    WITH won AS (
      INSERT INTO receipt VALUES (#{Integer(key)})
      ON CONFLICT (id) DO NOTHING RETURNING id
    ) INSERT INTO effect SELECT id FROM won
  SQL
end

def wait_for_writer(a, b)
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 3
  until a.exec_params("SELECT pg_backend_pid() = ANY(pg_blocking_pids($1))", [b.backend_pid]).getvalue(0, 0) == "t"
    raise "no observed wait" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    sleep 0.005
  end
end

def replacement_schedule(a, b, lines)
  a.exec("CREATE TABLE versions(id integer PRIMARY KEY, generation integer, marker integer)")
  %w[beforeSnapshot duringWait cancelled].product([false, true], [2, 4]).each do |timing, guard, desired|
    a.exec("TRUNCATE versions; INSERT INTO versions VALUES (1,1,2)")
    a.exec("BEGIN; DELETE FROM versions; INSERT INTO versions VALUES (1,2,2)")
    a.exec("COMMIT") if timing == "beforeSnapshot"
    b.exec("BEGIN ISOLATION LEVEL READ COMMITTED")
    predicate = guard ? " AND generation=1" : ""
    b.send_query("UPDATE versions SET marker=#{desired} WHERE id=1#{predicate}")
    unless timing == "beforeSnapshot"
      wait_for_writer(a, b)
      a.exec(timing == "cancelled" ? "ROLLBACK" : "COMMIT")
    end
    count = b.get_last_result.cmd_tuples
    b.exec("COMMIT")
    rows = a.exec("SELECT generation, marker FROM versions").values
    raise unless rows.one?
    gen, marker = rows.first.map { Integer(_1) }
    lines << "#guard Sigfactory.RollbackObject.scheduled .#{timing} #{guard} ⟨1,2⟩ ⟨2,2⟩ #{desired} == ⟨#{count}, some ⟨#{gen},#{marker}⟩⟩"
  end
end

def compare(a, b, lines, level, same, commit, second_commit)
  key = same ? 1 : 2
  a.exec("TRUNCATE receipt, effect")
  a.exec("BEGIN ISOLATION LEVEL #{level}")
  raise unless a.exec(claim_sql(1)).cmd_tuples == 1
  b.exec("BEGIN ISOLATION LEVEL #{level}")
  b.send_query(claim_sql(key))
  if same
    wait_for_writer(a, b)
  else
    # Require progress while the first transaction is still open.
    raise unless b.get_last_result.cmd_tuples == 1
  end
  a.exec(commit ? "COMMIT" : "ROLLBACK")
  if same
    begin
      won = b.get_last_result.cmd_tuples
      response = won == 1 ? "inserted" : "skipped"
    rescue PG::TRSerializationFailure
      raise unless commit && level == "REPEATABLE READ"
      response = "restart"
      b.exec("ROLLBACK")
      b.exec("BEGIN ISOLATION LEVEL REPEATABLE READ")
      won = b.exec(claim_sql(key)).cmd_tuples
    end
    lines << "#guard decide (reply #{level == 'REPEATABLE READ'} #{commit} = .#{response})"
    raise unless won == (commit ? 0 : 1)
  end
  b.exec(second_commit ? "COMMIT" : "ROLLBACK")
  [1, 2].each do |id|
    events = []
    events.concat([".claim 1", ".finish 1 #{commit}"]) if id == 1
    events.concat([".claim 2", ".finish 2 #{second_commit}"]) if id == key
    seen, updates = a.exec_params("SELECT (SELECT count(*) FROM receipt WHERE id=$1), (SELECT count(*) FROM effect WHERE id=$1)", [id]).values.first.map(&:to_i)
    model = if same && id == 1
      "contested #{level == 'REPEATABLE READ'} #{commit} #{second_commit}"
    else
      "[#{events.join(",")}].foldl advance initialRace"
    end
    lines << "#guard decide ((#{model}).durable = ⟨#{seen == 1},#{updates}⟩)"
  end
end

lines = ["import Outbox", "open Sigfactory.Outbox"]
lines.insert(0, "import CreateCompletion", "import RevisionGuard", "import RelationFirst")
lines << "open Sigfactory.CreateCompletion"
ARGV.each_with_index { |root, i| puts "Corpus #{i}: #{InsertGuard.census(root)}" }
InsertGuard.compare({adapter: "sqlite3", database: ":memory:"}, lines)
CreateCompletion.compare({adapter: "sqlite3", database: ":memory:"}, lines)
RollbackObject.compare({adapter: "sqlite3", database: ":memory:"}, lines)
RevisionGuard.compare({adapter: "sqlite3", database: ":memory:"}, lines)
RelationFirst.compare({adapter: "sqlite3", database: ":memory:"}, lines)
Dir.mktmpdir do |dir|
  data = File.join(dir, "data")
  system("initdb", "-D", data, "--no-locale", "-A", "trust", out: File::NULL, exception: true)
  system("pg_ctl", "-D", data, "-l", File.join(dir, "log"), "-o",
         "-c listen_addresses='' -k #{Shellwords.escape(dir)}", "-w", "start", exception: true)
  begin
    InsertGuard.compare({adapter: "postgresql", host: dir, database: "postgres"}, lines)
    CreateCompletion.compare({adapter: "postgresql", host: dir, database: "postgres"}, lines)
    RollbackObject.compare({adapter: "postgresql", host: dir, database: "postgres"}, lines)
    RevisionGuard.compare({adapter: "postgresql", host: dir, database: "postgres"}, lines)
    RelationFirst.compare({adapter: "postgresql", host: dir, database: "postgres"}, lines)
    opts = {host: dir, dbname: "postgres", options: "-c statement_timeout=5000"}
    PG.connect(**opts) do |a|
      PG.connect(**opts) do |b|
        a.exec("CREATE TABLE receipt(id integer PRIMARY KEY); CREATE TABLE effect(id integer NOT NULL)")
        ["READ COMMITTED", "REPEATABLE READ"].each do |level|
          [false, true].repeated_permutation(3) { |bits| compare(a, b, lines, level, *bits) }
        end
        replacement_schedule(a, b, lines)
        puts "PostgreSQL #{a.server_version}"
      end
    end
  ensure
    system("pg_ctl", "-D", data, "-m", "fast", "-w", "stop", exception: true)
  end
end
SelectorReplay.verify(lines)
puts "#{lines.length - 6} guard, reply and key comparisons"
