# frozen_string_literal: true

require "active_record"
require "sqlite3"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:checks) { |t| t.integer :score }
class Check < ActiveRecord::Base
  attr_accessor :flags, :events
  after_save :observe_test, if: :events

  def test(i)
    @seen << i
    flags.fetch(i) { saved_change_to_score? }
  end

  def observe_test
    @seen = []
    answer = flags.size == 1 ? (test(0) || test(1)) : (test(0) || test(1) || test(2))
    events << [answer, @seen]
  end
end

lines = ["import SavePredicate", "open Sigfactory.PredicateTree Sigfactory.SaveBoundary"]
total = reached = differences = 0
[1, 2].each do |n|
  [true, false].repeated_permutation(n) do |flags|
    [nil, 0, 1].repeated_permutation(2) do |a, b|
      row = Check.create!(score: a).reload
      row.flags = flags
      row.events = []
      row.update!(score: b)
      row.save!
      raise unless row.events.size == 2
      total += 1
      reached += 1 if row.events.first.last.include?(n)
      differences += 1 if row.events.first != row.events.last
      scalar = ->(v) { v.nil? ? "none" : "(some #{v})" }
      state = "(⟨#{scalar.call(a)}, #{scalar.call(a)}, #{scalar.call(b)}⟩ : State (Option Nat))"
      tree = n.times.reduce("(.leaf 0)") { |lhs, i| "(.gate false #{lhs} (.leaf #{i + 1}))" }
      row.events.each do |value, trace|
        state = "(save #{state})"
        env = "fun i => (#{flags} ++ [(observe none none #{state}).1])[i]?"
        lines << "#guard decideTree (#{env}) #{tree} == some (#{value}, #{trace})"
      end
    end
  end
end
SelectorReplay.verify(lines.uniq)
puts "#{total} pairs, #{reached} reached, #{differences} differences"
