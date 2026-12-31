# frozen_string_literal: true

require "set"

Pair = Struct.new(:left, :right) do
  def fill
    self.left ||= right
  end

  def keep
    self.left &&= right
  end

  def copy
    self.left = right
  end

  def back
    self.right = left
  end
end

seeds = [nil, false, true, 0, "pear"].product([nil, false, true, 1, "plum"])
{ fill: 55, keep: 61, copy: 69 }.each do |op, expected|
  total = seeds.sum do |a, b|
    queue = [Pair.new(a, b)]
    seen = Set.new
    results = { op => Set.new, back: Set.new }
    queue.each do |pair|
      next unless seen.add?(pair)

      results.each do |call, values|
        child = pair.dup
        values.add(child.public_send(call))
        queue << child
      end
    end

    enabled = { fill: !a, keep: !!a, copy: true }.fetch(op)
    states = Set[Pair.new(a, b), Pair.new(a, a)]
    states.add(Pair.new(b, b)) if enabled
    raise unless states == seen
    raise unless results.values.all? { |xs| xs == (enabled ? Set[a, b] : Set[a]) }

    seen.size
  end
  raise unless total == expected

  puts "#{op}: #{total} states, #{2 * total} calls"
end

# Reading the right slot inside an expression is insufficient.
pair = Pair.new(nil, 1)
pair.left ||= pair.right.to_s
raise if [nil, 1].include?(pair.left)
