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
Dir.mktmpdir do |dir|
  FileUtils.cp(File.expand_path("../lean/SaveBoundary.lean", __dir__), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "#{diffs}/#{values.size**3 * filters.size} predicate pairs differed after the extra save"
puts "#{changes}/#{values.size**4 * filters.size} filtered firing counts differed across phases"
