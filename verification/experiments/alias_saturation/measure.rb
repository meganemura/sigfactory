# frozen_string_literal: true

def sweep(slots, order)
  out = slots.dup
  write = lambda do |i, value|
    out[i] = out[i] && out[i] != value ? :wild : value
  end
  slots.each_index { |i| write.call(i, :send) }
  order.each { |i| write.call(i, i.zero? ? :class_eval : out[i - 1]) }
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
      after = sweep(slots, order)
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
