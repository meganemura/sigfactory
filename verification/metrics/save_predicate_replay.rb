# frozen_string_literal: true

require "active_record"
require "sqlite3"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:checks) { |t| t.integer :score }
class Check < ActiveRecord::Base
  attr_accessor :flags, :events, :gate, :suffix, :calls
  after_save :observe_test, if: :events

  def test(i)
    @seen << i
    flags.fetch(i) { saved_change_to_score? }
  end

  def trailing
    @seen << flags.size + 1
    self.calls += 1
    suffix
  end

  def observe_test
    @seen = []
    answer = flags.size == 1 ? (test(0) || test(1)) : (test(0) || test(1) || test(2))
    answer = answer || trailing if gate == :or
    answer = answer && trailing if gate == :and
    events << [answer, @seen]
  end
end

lines = ["import SavePredicate", "open Sigfactory.PredicateTree Sigfactory.SaveBoundary"]
lines << "open Sigfactory.SavePredicate"
counts = Hash.new { |h, k| h[k] = Hash.new(0) }
[1, 2].each do |n|
  [true, false].repeated_permutation(n) do |flags|
    [nil, 0, 1].repeated_permutation(2) do |a, b|
      [[nil, false], [:or, true], [:or, false], [:and, true], [:and, false]].each do |gate, suffix|
        row = Check.create!(score: a).reload
        row.flags = flags
        row.gate, row.suffix = gate, suffix
        row.events = []
        row.calls = 0
        row.update!(score: b)
        mid = row.calls
        row.save!
        final = row.calls
        raise unless row.events.size == 2
        summary = counts[gate]
        summary[:total] += 1
        summary[:reached] += 1 if row.events.first.last.include?(n)
        before, after = row.events
        if before.first != after.first
          summary[:branch] += 1
        elsif before.last != after.last
          summary[:hidden] += 1
          summary[:hidden_state] += 1 if mid != final
        end
        if gate && before == after && mid != final
          summary[:same_trace_changed_state] += 1
          summary[:same_trace_changed_presence] += 1 if mid.positive? != final.positive?
        end
        scalar = ->(v) { v.nil? ? "none" : "(some #{v})" }
        state = "(⟨#{scalar.call(a)}, #{scalar.call(a)}, #{scalar.call(b)}⟩ : State (Option Nat))"
        if gate
          lhs = "(#{flags.any?}, [])"
          first = "(answer #{lhs} #{n} (observe none none (save #{state})).1)"
          second = "(answer #{lhs} #{n} (observe none none (save (save #{state}))).1)"
          lines << "#guard cumulative Nat.succ #{gate == :and} #{first} #{second} 0 == (#{mid}, #{final})"
        end
        tree = n.times.reduce("(.leaf 0)") { |lhs, i| "(.gate false #{lhs} (.leaf #{i + 1}))" }
        tree = "(.gate #{gate == :and} #{tree} (.leaf #{n+1}))" if gate
        row.events.each do |value, trace|
          state = "(save #{state})"
          env = "fun i => (#{flags} ++ [(observe none none #{state}).1, #{suffix}])[i]?"
          lines << "#guard decideTree (#{env}) #{tree} == some (#{value}, #{trace})"
        end
      end
    end
  end
end
# Failures are rescued outside the transaction.
class SuffixError < StandardError; end

class RaisingCheck < ActiveRecord::Base
  self.table_name = "checks"
  attr_accessor :trigger, :prior, :armed, :attempts

  after_save :evaluate_suffix, if: -> { armed == :raising }
  after_commit :evaluate_suffix, if: -> { armed == :committed }

  def evaluate_suffix
    left = prior || saved_change_to_score?
    if trigger
      left && raise(SuffixError)
    else
      left || raise(SuffixError)
    end
  end
end

changed = same_failure = 0
outcomes = Hash.new(0)
scalar = ->(v) { v.nil? ? "none" : "(some #{v})" }
[false, true].repeated_permutation(4) do |shared, extra, trigger, prior|
  [nil, 0, 1].repeated_permutation(2) do |a, b|
    observations = [:raising, :committed].map do |phase|
      row = RaisingCheck.create!(score: a).reload
      row.trigger, row.prior, row.armed, row.attempts = trigger, prior, phase, 0
      run = lambda do
        row.attempts = 1
        row.update!(score: b)
        if extra
          row.attempts = 2
          row.save!
        end
      end
      failed = 0
      begin
        shared ? RaisingCheck.transaction { run.call } : run.call
      rescue SuffixError
        failed = row.attempts
      end
      stored = RaisingCheck.find(row.id).score
      outcomes[[phase, extra, failed]] += 1
      state = "(⟨#{scalar.call(a)}, #{scalar.call(a)}, #{scalar.call(b)}⟩ : State (Option Nat))"
      lines << "#guard #{phase} #{shared} #{extra} #{trigger} (#{prior}, []) 0 none none #{state} == " \
               "(#{failed}, #{scalar.call(stored)})"
      [failed, stored]
    end
    early, late = observations
    raise if !shared && early.first != late.first
    changed += 1 if early.last != late.last
    same_failure += 1 if early.last != late.last && early.first == late.first
  end
end
puts outcomes.inspect
puts "Phase readback changes: #{changed}, including #{same_failure} at equal failure positions"
SelectorReplay.verify(lines.uniq)
puts counts.inspect
