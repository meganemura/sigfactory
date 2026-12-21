# frozen_string_literal: true

require_relative "../lean/selector_replay"

# Local synthetic snapshots. IDs represent trusted definitions, not names.
lines = ["import EachSelector", "open Sigfactory.EachSelector"]
deps = %w[iterate append symbolTest hashTest]
lines << "def expected : Pins := fun d => match d with " +
  deps.zip([1, 2, 3, 3]).map { |name, id| "| .#{name} => #{id}" }.join(" ")
slots = {ok: ->(id) { "[some .miss, some (.body #{id}), none]" },
         override: ->(id) { "[some (.body 99), some (.body #{id})]" },
         unknown: ->(id) { "[none, some (.body #{id})]" }}
counts = Hash.new(0)
slots.keys.repeated_permutation(4).with_index do |states, i|
  cases = deps.zip(states, [1, 2, 3, 3]).map do |name, state, id|
    "| .#{name} => #{slots.fetch(state).call(id)}"
  end
  lines << "def obs#{i} : Observations := fun d => match d with #{cases.join(" ")}"
  [false, true].each do |push|
    valid = states.each_with_index.all? { |state, j| state == :ok || (j == 1 && !push) }
    counts[[push, valid]] += 1
    lines << "#guard validated #{push} expected obs#{i} == #{valid}"
  end
end
SelectorReplay.verify(lines)
p counts
