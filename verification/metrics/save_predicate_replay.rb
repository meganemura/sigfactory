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
# Fault injection applies only to the first attempt. The caller then
# reloads by id and repeats the operation on the persisted value.
retry_counts = Hash.new(0)
[:set, :add].product([0, 1, 2], [0, 1, 2], [false, true], [false, true]).each do |kind, a, arg, trigger, prior|
  op = kind == :set ? ->(_) { arg } : ->(x) { x + arg }
  term = kind == :set ? "(fun _ : Nat => #{arg})" : "(fun x : Nat => x + #{arg})"
  results = [:raising, :committed].map do |phase|
    row = RaisingCheck.create!(score: a).reload
    row.trigger, row.prior, row.armed = trigger, prior, phase
    failed = 0
    begin
      row.update!(score: op.call(row.score))
    rescue SuffixError
      failed = 1
      row = RaisingCheck.find(row.id)
      row.update!(score: op.call(row.score))
    end
    value = RaisingCheck.find(row.id).score
    dirty = row.saved_change_to_score?
    state = "(⟨#{a}, #{a}, #{op.call(a)}⟩ : State Nat)"
    attempt = "(#{phase} false false #{trigger} (#{prior}, []) 0 none none #{state})"
    lines << "#guard (#{attempt}.1, retryOnce #{term} none none #{a} #{attempt}) == (#{failed}, #{value}, #{dirty})"
    [failed, value, dirty]
  end
  before, after = results
  raise unless before.first == after.first
  retry_counts[[kind, :retried]] += 1 if before.first == 1
  retry_counts[[kind, :value]] += 1 if before[1] != after[1]
  retry_counts[[kind, :flag_only]] += 1 if before[1] == after[1] && before[2] != after[2]
end
puts retry_counts.inspect
# Audit rows measure committed applications independently of receipt lookup.
ActiveRecord::Base.connection.create_table(:receipts) { |t| t.integer :request_id, null: false, index: {unique: true} }
ActiveRecord::Base.connection.create_table(:applications) { |t| t.integer :request_id, null: false }
class Receipt < ActiveRecord::Base; end
class Application < ActiveRecord::Base; end

def apply_request(id)
  row = RaisingCheck.find(id)
  row.update!(score: row.score + 1)
  Application.create!(request_id: id)
end

receipt_counts = Hash.new(0)
[0, 1, 2].product([false, true], [false, true], [0, 1, 2], [:add, :set]).each do |a, written, recorded, arg, kind|
  # One fresh operation per row in this fixture.
  id = RaisingCheck.create!(score: a).id
  begin
    RaisingCheck.transaction do
      Receipt.create!(request_id: id) if recorded || !written
      apply_request(id) if written || !recorded
      raise SuffixError unless written || recorded
    end
    raise SuffixError
  rescue SuffixError
    raise unless Receipt.exists?(request_id: id) == recorded
    raise unless Application.where(request_id: id).count == (written ? 1 : 0)
  end

  other = RaisingCheck.find(id)
  other.update!(score: kind == :add ? other.score + arg : arg)
  term = kind == :add ? "(fun x : Nat => x + #{arg})" : "(fun _ : Nat => #{arg})"
  2.times do
    RaisingCheck.transaction do
      next if Receipt.exists?(request_id: id)
      Receipt.create!(request_id: id)
      apply_request(id)
    end
  end
  value = RaisingCheck.find(id).score
  count = Application.where(request_id: id).count
  receipt_counts[count] += 1
  lines << "#guard (let result := recover Nat.succ #{term} #{a} #{written} #{recorded}; " \
           "(result.value, result.applications)) == (#{value}, #{count})"
end
puts "Committed applications: #{receipt_counts.inspect}"
def attempt_once(id, commit)
  RaisingCheck.transaction do
    next if Receipt.exists?(request_id: id)
    Receipt.create!(request_id: id)
    apply_request(id)
    raise ActiveRecord::Rollback unless commit
  end
end

actions = {abort: ".attempt false", commit: ".attempt true",
           overwrite: ".outside (fun _ => 0)", double: ".outside (fun x => x * 2)"}
actions.keys.repeated_permutation(3) do |schedule|
  id = RaisingCheck.create!(score: 1).id
  schedule.each do |action|
    case action
    when :abort, :commit then attempt_once(id, action == :commit)
    when :overwrite then RaisingCheck.find(id).update!(score: 0)
    when :double
      writer = RaisingCheck.find(id)
      writer.update!(score: writer.score * 2)
    end
  end
  attempt_once(id, true)
  raise unless Application.where(request_id: id).count == 1 && Receipt.exists?(request_id: id)
  terms = schedule.map { actions.fetch(_1) }.join(", ")
  lines << "#guard orderedOnce Nat.succ 1 [#{terms}] == #{RaisingCheck.find(id).score}"
end
puts "Ordered receipt schedules: #{actions.size**3}"
# Independent objects in a fixed serial order, not a concurrent workload.
observed = Hash.new { |h, k| h[k] = [] }
matches = Hash.new(0)
[0, 1, 2].product([false, true], [0, 1, 2], [:add, :set]).each do |a, persisted, arg, kind|
  other = kind == :add ? ->(x) { x + arg } : ->(_) { arg }
  term = kind == :add ? "(fun x : Nat => x + #{arg})" : "(fun _ : Nat => #{arg})"
  # Specify exactly one successful increment in the actual commit order.
  expected = persisted ? other.call(a + 1) : other.call(a) + 1
  lines << "#guard onceResult Nat.succ #{term} #{a} #{persisted} == #{expected}"
  [:frozen, :recompute].each do |policy|
    row = RaisingCheck.create!(score: a).reload
    row.trigger = row.prior = true
    row.armed = persisted ? :committed : :raising
    target = row.score + 1
    begin
      row.update!(score: target)
      raise "expected injected fault"
    rescue SuffixError
      writer = RaisingCheck.find(row.id)
      writer.update!(score: other.call(writer.score))
    end
    fresh = RaisingCheck.find(row.id)
    input = fresh.score
    observed[[a, input]] << expected
    fresh.update!(score: policy == :frozen ? target : input + 1)
    actual = RaisingCheck.find(row.id).score
    matches[policy] += 1 if actual == expected
    expression = "freshInput Nat.succ #{term} #{a} #{persisted}"
    operation = policy == :frozen ? "Nat.succ #{a}" : "Nat.succ (#{expression})"
    lines << "#guard (#{expression}, #{operation}) == (#{input}, #{actual})"
  end
end
ambiguous = observed.count { |_, results| results.uniq.size > 1 }
raise unless ambiguous.positive?
puts "Intervening writes: #{matches.inspect} of 36, ambiguous inputs #{ambiguous}/#{observed.size}"
schedules = 0
(0..3).each do |size|
  [false, true].repeated_permutation(size) do |phases|
    [:set, :add].each do |kind|
      op = kind == :set ? ->(_) { 1 } : ->(x) { x + 1 }
      term = kind == :set ? "(fun _ : Nat => 1)" : "Nat.succ"
      id = RaisingCheck.create!(score: 0).id
      phases.each do |persisted|
        row = RaisingCheck.find(id)
        row.trigger = row.prior = true
        row.armed = persisted ? :committed : :raising
        begin
          row.update!(score: op.call(row.score))
          raise "expected injected fault"
        rescue SuffixError
          next
        end
      end
      row = RaisingCheck.find(id)
      initial = row.score
      row.update!(score: op.call(initial))
      final = RaisingCheck.find(id).score
      lines << "#guard reloads #{term} 0 #{phases} == #{initial}"
      lines << "#guard #{term} (applyN #{term} 0 #{phases.count(true)}) == #{final}"
      schedules += 1
    end
  end
end
puts "Mixed retry schedules: #{schedules}"
puts "Phase readback changes: #{changed}, including #{same_failure} at equal failure positions"
SelectorReplay.verify(lines.uniq)
puts counts.inspect
