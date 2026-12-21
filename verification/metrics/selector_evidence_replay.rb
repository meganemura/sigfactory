# frozen_string_literal: true

require_relative "../lean/selector_evidence"

stamp = [12, 34, 56]
pins = [1, 3, 3, 2]
rows = SelectorEvidence::DEPS.zip(pins).map { |d, pin| [stamp, d, ["miss", pin, nil]] }
lines = ["import EachSelector", "open Sigfactory.EachSelector"]
check = lambda do |data, push, expected|
  term = SelectorEvidence.term([stamp, push, pins], data)
  lines << "#guard (#{term}) == #{expected}"
end
check.call(rows, true, true)
check.call(rows.take(3), false, true)
check.call(rows, false, false)
check.call(rows.reverse, true, false)
rows.each_index do |i|
  check.call(rows.take(i) + rows.drop(i + 1), true, false)
  check.call(rows.dup.fill(rows[(i + 1) % 4], i, 1), true, false)
  stamp.each_index do |j|
    copy = rows.map(&:dup)
    copy[i][0] = stamp.dup.fill(99, j, 1)
    check.call(copy, true, false)
  end
  [[], [nil, pins[i]], ["blocked"], [99]].each do |slots|
    copy = rows.map(&:dup)
    copy[i][2] = slots
    check.call(copy, true, false)
  end
end
[-1, true, 1.5, "raw", 2**64].each do |bad|
  begin
    SelectorEvidence.term([stamp, true, pins], [[stamp, "iterate", [bad]]])
    raise "invalid slot accepted"
  rescue ArgumentError
    next
  end
end
SelectorReplay.verify(lines)
puts "#{lines.size - 2} checks and five rejected malformed inputs"
