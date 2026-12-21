# frozen_string_literal: true

require_relative "../lean/selector_replay"

operations = {
  "[]" => ->(h) { h[:other] = 1 },
  "[.replace none]" => ->(h) { h.delete(:x) },
  "[.replace (some 0)]" => ->(h) { h[:x] = nil },
  "[.replace (some 2)]" => ->(h) { h[:x] = 2 }
}
lines = ["import RecordBranches", "open Sigfactory.RecordBranches Sigfactory.RecordHistory Sigfactory.RecordWidth",
         "def sameCells (actual : Option (List (Option Nat))) (expected : List (Option Nat)) := " \
         "actual.any fun xs => xs.all expected.contains && expected.all xs.contains"]
count = 0
[{}, { x: 2 }].each do |seed|
  start = seed.empty? ? "none" : "(some 2)"
  operations.keys.repeated_permutation(3) do |left, right, suffix|
    observed = [true, false].map do |flag|
      patch = seed.dup
      if flag
        operations.fetch(left).call(patch)
      else
        operations.fetch(right).call(patch)
      end
      operations.fetch(suffix).call(patch)
      value = { x: "old" }.merge(patch).fetch(:x)
      token = { nil => 0, "old" => 1, 2 => 2 }.fetch(value)
      "some #{token}"
    end
    join = "(join (summary #{start} #{left}) (summary #{start} #{right}))"
    lines << "#guard sameCells (bound [some 1] (after #{join} #{suffix})) [#{observed.uniq.join(',')}]"
    count += 1
  end
end
lines << "#guard (bound [some 1] (after (join .absent .unlisted) [])).isNone"
lines << "#guard sameCells (bound [some 1] (after (join .absent .unlisted) [.replace none])) [some 1]"
SelectorReplay.verify(lines)
puts "#{count} branch pairs and two unknown controls passed"
