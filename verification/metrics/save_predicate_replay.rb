# frozen_string_literal: true

require "active_record"
require "sqlite3"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:checks) { |t| t.integer :score }
class Check < ActiveRecord::Base
  attr_accessor :flags, :events, :gate, :suffix
  after_save :observe_test, if: :events

  def test(i)
    @seen << i
    flags.fetch(i) { saved_change_to_score? }
  end

  def trailing
    @seen << flags.size + 1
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
counts = Hash.new { |h, k| h[k] = Hash.new(0) }
[1, 2].each do |n|
  [true, false].repeated_permutation(n) do |flags|
    [nil, 0, 1].repeated_permutation(2) do |a, b|
      [[nil, false], [:or, true], [:or, false], [:and, true], [:and, false]].each do |gate, suffix|
        row = Check.create!(score: a).reload
        row.flags = flags
        row.gate, row.suffix = gate, suffix
        row.events = []
        row.update!(score: b)
        row.save!
        raise unless row.events.size == 2
        summary = counts[gate]
        summary[:total] += 1
        summary[:reached] += 1 if row.events.first.last.include?(n)
        before, after = row.events
        if before.first != after.first
          summary[:branch] += 1
        elsif before.last != after.last
          summary[:hidden] += 1
        end
        scalar = ->(v) { v.nil? ? "none" : "(some #{v})" }
        state = "(⟨#{scalar.call(a)}, #{scalar.call(a)}, #{scalar.call(b)}⟩ : State (Option Nat))"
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
SelectorReplay.verify(lines.uniq)
puts counts.inspect
