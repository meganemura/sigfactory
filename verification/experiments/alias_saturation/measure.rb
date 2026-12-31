# frozen_string_literal: true

def sweep(slots, order, sources)
  out = slots.dup
  write = lambda do |i, value|
    out[i] = out[i] && out[i] != value ? :wild : value
  end
  slots.each_index { |i| write.call(i, :send) }
  order.each { |i| write.call(i, sources[i] ? out.fetch(sources[i]) : :class_eval) }
  out
end

expected = [0, 1, 12, 93, 662]
expected.each_with_index do |misses, offset|
  n = offset + 2
  cases = stale = longest = 0
  (0...n).to_a.permutation do |order|
    cases += 1
    slots = Array.new(n)
    changes = 0
    first_plateau = nil
    loop do
      after = sweep(slots, order, [nil, *(0...n - 1)])
      first_plateau ||= after if slots.count(nil) == after.count(nil)
      break if slots == after

      changes += 1
      raise if changes > 2 * n

      slots = after
    end
    raise unless slots == Array.new(n, :wild)

    stale += 1 unless first_plateau.last == :wild
    longest = [longest, changes].max
  end
  raise unless stale == misses

  puts "slots=#{n} cases=#{cases} stale=#{stale} max_changes=#{longest}"
end

# A single incoming edge per slot. Following four edges reaches the seed
# or stays inside the four slots forever.
order = (0...4).to_a
graphs = stale = 0
(order + [nil]).repeated_permutation(4) do |sources|
  expected_slots = order.map do |i|
    4.times { i = sources.fetch(i) if i }
    i ? :send : :wild
  end
  slots = Array.new(4)
  2.times { slots = sweep(slots, order, sources) }
  stale += 1 if slots != expected_slots
  6.times { slots = sweep(slots, order, sources) }
  raise unless slots == expected_slots && sweep(slots, order, sources) == slots

  graphs += 1
end
raise unless graphs == 625 && stale == 27

puts "graphs=#{graphs} stale=#{stale}"
