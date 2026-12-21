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
samples = rows.map { |ids, dep, slots| [ids, [dep, 0], slots] }
samples << [stamp, ["iterate", 1], [1]]
keys = samples.map { _1[1] }
batch = lambda do |inventory, evidence, expected|
  term = SelectorEvidence.term([stamp, true, pins, inventory], evidence, contexts: true)
  lines << "#guard (#{term}) == #{expected}"
end
batch.call(keys, samples, true)
batch.call(keys, samples.reverse, false)
batch.call(keys, samples.take(4), false)
batch.call(keys.drop(1), samples.drop(1), true)
batch.call(keys.drop(2), samples.drop(2), false)
batch.call(keys + [keys.last], samples + [samples.last], false)
[[stamp, [99]], [stamp.reverse, [1]], [stamp, [nil, 1]]].each do |ids, slots|
  batch.call(keys, samples.take(4) + [[ids, keys.last, slots]], false)
end
# Same class, different lookup. A trace of only the first path misses it.
extra = {}
def extra.is_a?(_klass) = true
raise unless extra.class == Hash && extra.is_a?(Symbol) && !{}.is_a?(Symbol)

# Tags 1 and 2 are initial, 3 is a possible push on the other path.
lines << "def testKey : Nat → Key | 1 => (.symbolTest, 0) | 2 => (.hashTest, 0) | _ => (.hashTest, 1)"
alternate = ["hashTest", 1]
full = keys + [alternate]
[ [keys, samples, false],
  [full, samples + [[stamp, alternate, [99]]], false],
  [full, samples + [[stamp, alternate, [3]]], true] ].each do |inventory, evidence, expected|
  accepted = SelectorEvidence.term([stamp, true, pins, inventory], evidence, contexts: true)
  list = inventory.map { SelectorEvidence.key(_1) }.join(",")
  lines << "#guard ((#{accepted}) && coversTests [#{list}] testKey [1,2] [3]) == #{expected}"
end
SelectorReplay.verify(lines)
puts "#{lines.count { _1.start_with?("#guard") }} checks and five rejected malformed inputs"
