# frozen_string_literal: true

require "active_record"
require "sqlite3"
require "tmpdir"
require "fileutils"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:samples) { |t| t.integer :score }
class Sample < ActiveRecord::Base
  attr_accessor :events, :filters
  after_update(if: :saved_change_to_score?) { events << [:matched, nil] if events }

  %i[before_save after_save after_commit].each do |phase|
    public_send(phase) do
      events << [phase, probes(self, filters)] if events
    end
  end
end

def scalar(value)
  value.nil? ? "none" : "(some #{value})"
end

def constraint(value)
  value == :omit ? "none" : "(some #{scalar(value)})"
end

def probes(row, filters)
  filters.map do |options|
    [row.saved_change_to_score?(**options), row.will_save_change_to_score?(**options)]
  end
end

values = [nil, 0, 1]
pairs = [:omit, *values].repeated_permutation(2).to_a
filters = pairs.map { |a, b| {from: a, to: b}.reject { |_, v| v == :omit } }
terms = pairs.map { |a, b| "(#{constraint(a)}, #{constraint(b)})" }
lines = ["import SaveBoundary", "open Sigfactory.SaveBoundary",
         "def filters : List (Option (Option Nat) × Option (Option Nat)) := [#{terms.join(", ")}]",
         "def checkRow (s : State (Option Nat)) := filters.map fun p => observe p.1 p.2 s"]
diffs = 0
values.repeated_permutation(3) do |a, b, c|
  results = [false, true].map do |extra|
    row = Sample.create!(score: a).reload
    row.score = b
    row.save!
    row.save! if extra
    row.score = c
    actual = probes(row, filters)
    state = "⟨#{scalar(a)}, #{scalar(b)}, #{scalar(b)}⟩"
    state = "save (#{state} : State (Option Nat))" if extra
    expected = actual.map { |x, y| "(#{x}, #{y})" }
    lines << "#guard checkRow { (#{state} : State (Option Nat)) with current := #{scalar(c)} } == [#{expected.join(", ")}]"
    row.save!
    [actual, probes(row, filters)]
  end
  raise "did not converge" unless results[0].last == results[1].last
  diffs += results[0].first.zip(results[1].first).count { |x, y| x != y }
end
# Compare two saves on one instance in one transaction.
lines << "def phases (s : State (Option Nat)) (n t : Option Nat) := filters.map fun p => trace p.1 p.2 s n t"
changes = 0
values.repeated_permutation(4) do |a, b, c, tail|
  row = Sample.create!(score: a).reload
  row.events = []
  row.filters = filters
  Sample.transaction do
    row.score = b
    row.save!
    row.score = c
    row.save!
    row.score = tail
    raise unless row.events.map(&:first).reject { _1 == :matched } == %i[before_save after_save before_save after_save]
  end
  raise unless row.events.map(&:first).reject { _1 == :matched } == %i[before_save after_save before_save after_save after_commit]
  lines << "#guard (firings none none (⟨#{scalar(a)}, #{scalar(a)}, #{scalar(b)}⟩ : State (Option Nat)) #{scalar(c)} #{scalar(tail)}).1 == #{row.events.count { _1.first == :matched }}"
  expected = row.events.reject { _1.first == :matched }.map(&:last).transpose.map do |history|
    changes += 1 if [history[1], history[3]].count(&:first) != [history[4]].count(&:first)
    "[#{history.map { |x, y| "(#{x}, #{y})" }.join(", ")}]"
  end
  lines << "#guard phases ⟨#{scalar(a)}, #{scalar(a)}, #{scalar(b)}⟩ #{scalar(c)} #{scalar(tail)} == [#{expected.join(", ")}]"
end
# Use the saved transition for the stable gate. An unsaved assignment
# before commit can invalidate a gate that uses the live value instead.
class Gated < ActiveRecord::Base
  self.table_name = "samples"
  attr_accessor :counts

  after_save :at_save, if: :prior_present?
  after_commit :at_commit, if: :prior_present?
  after_save :live_save, if: :live_one?
  after_commit :live_commit, if: :live_one?

  def prior_present? = !score_before_last_save.nil?
  def live_one? = score == 1
  def at_save = (counts[0] += 1 if counts && saved_change_to_score?)
  def at_commit = (counts[1] += 1 if counts && saved_change_to_score?)
  def live_save = (counts[2] << saved_change_to_score if counts && saved_change_to_score?)
  def live_commit = (counts[3] << saved_change_to_score if counts && saved_change_to_score?)
end

def transitions(pairs)
  "[#{pairs.map { |x, y| "(#{scalar(x)}, #{scalar(y)})" }.join(", ")}]"
end

stable_diffs = counterexamples = masked = payload_diffs = 0
values.repeated_permutation(4) do |a, b, c, tail|
  row = Gated.create!(score: a).reload
  row.counts = [0, 0, [], []]
  Gated.transaction do
    row.update!(score: b)
    row.update!(score: c)
    row.score = tail
  end
  saves, commits, saved, committed = row.counts
  live_saves, live_commits = saved.size, committed.size
  masked += 1 if live_saves == live_commits && saved != committed
  payload_diffs += 1 if saved != committed
  lines << "#guard payloads #{b == 1} #{c == 1} #{tail == 1} (#{scalar(a)} : Option Nat) " \
           "#{scalar(b)} #{scalar(c)} == (#{transitions(saved)}, #{transitions(committed)})"
  first = "hits #{!a.nil?} (matchesPair none none (#{scalar(a)} : Option Nat) #{scalar(b)})"
  last = "hits #{!b.nil?} (matchesPair none none (#{scalar(b)} : Option Nat) #{scalar(c)})"
  lines << "#guard #{first} + #{last} == #{saves}"
  lines << "#guard #{last} == #{commits}"
  stable_diffs += 1 if saves != commits
  raise unless live_saves == [(a != b && b == 1), (b != c && c == 1)].count(true)
  raise unless live_commits == (b != c && tail == 1 ? 1 : 0)
  counterexamples += 1 if (live_saves != live_commits) != (a != b && b == 1)
end
raise unless counterexamples == 24 && masked.positive?
puts "Live guard: #{payload_diffs}/81 payload differences, #{masked} with equal counts"
puts "Symbol callbacks: #{stable_diffs} stable differences, #{counterexamples} live gate counterexamples"
class IndexedSave < ActiveRecord::Base
  self.table_name = "samples"
  attr_accessor :enabled, :position, :history, :entries
  after_save(if: :enabled) { record_entry(0) }
  after_commit(if: :enabled) { record_entry(1) }

  def record_entry(arm)
    entries[arm] << position
    history[arm] << [position, saved_change_to_score] if saved_change_to_score?
  end
end

entry_matches = silent_divergence = 0
entry_guards = []
aliases = exact_origins = silent_origins = 0
[0, 1].repeated_permutation(4) do |a, b, c, d|
  [false, true].repeated_permutation(4) do |g1, g2, g3, gc|
    row = IndexedSave.create!(score: a).reload
    row.history = [[], []]
    row.entries = [[], []]
    IndexedSave.transaction do
      [[g1, b], [g2, c], [g3, d]].each_with_index do |(gate, value), i|
        row.position = i
        row.enabled = gate
        row.update!(score: value)
      end
      row.enabled = gc
    end
    before, after = row.entries
    entry_guards << "#guard entries 0 #{[g1, g2, g3]} == #{before}"
    entry_guards << "#guard enter 2 #{gc} == #{after}"
    entry_matches += 1 if before == after
    silent_divergence += 1 if row.history.all?(&:empty?) && before != after
    raise "entry refinement failed" if before == after && row.history[0] != row.history[1]
    saved, committed = row.history.map { _1.map(&:last) }
    aliases += 1 if saved == committed && row.history[0] != row.history[1]
    earlier = "[(#{g1}, #{b}), (#{g2}, #{c})]"
    exact_origins += 1 if row.history[0] == row.history[1]
    silent_origins += 1 if row.history.all?(&:empty?)
    outputs = row.history.map do |events|
      events.map { |i, (x, y)| "(#{i}, #{x}, #{y})" }.join(", ")
    end
    last = "(endpoint #{a} #{earlier})"
    lines << "#guard indexed 0 (#{a} : Nat) #{earlier} ++ " \
             "tagged 2 #{g3} #{last} #{d} == [#{outputs[0]}]"
    lines << "#guard tagged 2 #{gc} #{last} #{d} == [#{outputs[1]}]"
  end
end
lines.concat(entry_guards.uniq)
puts "Same entry positions: #{entry_matches}/256, different despite silence: #{silent_divergence}/#{silent_origins}"
raise unless aliases == 2
puts "Origin matches: #{exact_origins}/256, both silent: #{silent_origins}"
puts "Three saves: #{aliases}/256 equal payloads from distinct positions"
# Independent snapshots of one row, no optimistic locking.
class Twin < ActiveRecord::Base
  self.table_name = "samples"
  attr_accessor :log, :options
  after_commit { log << [self, score, probes(self, options).map(&:first)] if log }
end

stale = hidden = changed_rows = changed_flags = flags_only = 0
[true, false].product([true, false]).each do |first, sparse|
  Twin.run_commit_callbacks_on_first_saved_instances_in_transaction = first
  Twin.partial_updates = sparse
  values.repeated_permutation(3) do |a, x, y|
    early, delayed = [false, true].map do |late|
      left = Twin.create!(score: a).reload
      right = Twin.find(left.id) unless late
      log = []
      left.log = log
      left.options = filters
      Twin.transaction do
        left.update!(score: x)
        right = Twin.find(left.id) if late
        right.log = log
        right.options = filters
        right.update!(score: y)
      end
      receiver, seen, answers = log.fetch(0)
      raise "unexpected callback" unless log.one? && receiver.equal?(first ? left : right)
      stored = Twin.find(left.id).score
      stale += 1 if !late && seen != stored
      hidden += 1 if !late && seen != stored && answers.first == (stored != a)
      baseline = late ? x : a
      origin = first ? a : baseline
      lines << "#guard receiverValue #{first} (#{scalar(x)} : Option Nat) #{scalar(y)} == #{scalar(seen)}"
      lines << "#guard readback #{sparse} (#{scalar(baseline)} : Option Nat) #{scalar(x)} #{scalar(y)} == #{scalar(stored)}"
      lines << "#guard (filters.map fun p => matchesPair p.1 p.2 #{scalar(origin)} #{scalar(seen)}) == #{answers}"
      [stored, answers]
    end
    raise "joint observation mismatch" unless (early == delayed) == (a == x || (first && (!sparse || y != a)))
    changed_rows += 1 if early.first != delayed.first
    changed_flags += 1 if early.last != delayed.last
    flags_only += 1 if early.last != delayed.last && early.first == delayed.first
  end
end
# Rescue outside the transaction so stale writes roll back both saves.
ActiveRecord::Base.connection.create_table(:counters) do |t|
  t.integer :score
  t.integer :lock_version, null: false, default: 0
end
class Counter < ActiveRecord::Base
end

rollbacks = silent = equal = 0
[true, false].product([0, 7]).each do |sparse, version|
  Counter.partial_updates = sparse
  values.repeated_permutation(3) do |a, x, y|
    early, delayed = [false, true].map do |late|
      left = Counter.create!(score: a, lock_version: version).reload
      raise unless left.lock_version == version
      right = late ? nil : Counter.find(left.id)
      stale_error = false
      begin
        Counter.transaction do
          left.update!(score: x)
          right ||= Counter.find(left.id)
          right.update!(score: y)
        end
      rescue ActiveRecord::StaleObjectError => error
        raise unless error.record.equal?(right)
        stale_error = true
      end
      final = Counter.find(left.id)
      initial = "(⟨#{scalar(a)}, #{version}⟩ : Versioned (Option Nat))"
      lines << "#guard locked #{late} #{sparse} #{initial} #{scalar(x)} #{scalar(y)} == " \
               "(#{stale_error}, ⟨#{scalar(final.score)}, #{final.lock_version}⟩)"
      [stale_error, final.score, final.lock_version]
    end
    raise "unexpected delayed failure" if delayed.first
    raise "unexpected rollback" if early.first && early.drop(1) != [a, version]
    raise "silent mismatch" unless (!early.first && early[1] != delayed[1]) == (sparse && a != x && a == y)
    rollbacks += 1 if early.first
    silent += 1 if !early.first && early != delayed
    equal += 1 if early == delayed
  end
end
puts "Locked pairs: #{rollbacks} stale, #{silent} both succeeded but differed, #{equal} equal"
Dir.mktmpdir do |dir|
  FileUtils.cp(File.expand_path("../lean/SaveBoundary.lean", __dir__), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "#{diffs}/#{values.size**3 * filters.size} predicate pairs differed after the extra save"
puts "#{changes}/#{values.size**4 * filters.size} filtered firing counts differed across phases"
puts "#{stale}/#{4 * values.size**3} receiver mismatches, #{hidden} hidden by the unfiltered flag"
puts "Load timing (108 pairs): #{changed_rows} row differences, #{changed_flags} filter differences, #{flags_only} filter-only"
