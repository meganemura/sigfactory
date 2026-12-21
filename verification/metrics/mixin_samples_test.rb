# frozen_string_literal: true

require_relative "mixin_samples"
require_relative "../lean/selector_replay"

key = [11, 2, 3]
target = [4, 5]
first = [*key, 0, *target]
second = [*key, 1, *target]
cases = [
  [0, [], :unobserved], [1, [], :incomplete], [1, [first], :observed],
  [2, [first, second], :observed], [2, [first], :incomplete],
  [2, [first, first], :incomplete], [2, [second, first], :incomplete],
  [2, [first, second.take(4)], :unknown], [2, [first, [*key, 1, 4, 6]], :conflict],
  [2, [[*key, 0, 7, 5], second], :conflict]
]
3.times do |i|
  stale = second.dup
  stale[i] += 1
  cases << [2, [first, stale], :stale]
end
lines = ["import MixinSamples", "open Sigfactory.MixinSamples"]
cases.each do |count, rows, expected|
  status = MixinSamples.status(key, count, target, rows)
  raise [status, expected].inspect unless status == expected

  samples = rows.map do |row|
    value = row.size == 4 ? "none" : "some (#{row.last(2).join(', ')})"
    "⟨⟨#{row.take(3).join(', ')}⟩, #{row[3]}, #{value}⟩"
  end
  lines << "#guard check ⟨11,2,3⟩ #{count} (4,5) [#{samples.join(', ')}] == #{status == :observed}"
end
[nil, [1], [*key, 0, 4, -1], [*key, 0, 4, 5.0]].each do |bad|
  raise unless MixinSamples.status(key, 1, target, [bad]) == :invalid
end
SelectorReplay.verify(lines)
puts "#{cases.size} Lean/Ruby controls and four malformed inputs passed"
