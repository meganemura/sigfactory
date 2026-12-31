# frozen_string_literal: true

# The trace forms part of the output. A failed action appends before raising.
def action(plan, trace, slot)
  trace << slot
  value = plan.fetch(slot)
  raise ArgumentError, slot.to_s if value == :fail

  value
end

def source(plan, trace)
  return action(plan, trace, 1) if action(plan, trace, 0)
  return unless action(plan, trace, 2)
  return action(plan, trace, 4) if action(plan, trace, 3)

  action(plan, trace, 5)
end

def folded(plan, trace)
  rest = -> { action(plan, trace, 5) }
  [[0, true, 1], [2, false, nil], [3, true, 4]].reverse_each.reduce(rest) do |later, (test, polarity, answer)|
    lambda do
      bit = action(plan, trace, test) ? true : false
      if bit == polarity
        answer && action(plan, trace, answer)
      else
        later.call
      end
    end
  end.call
end

def observe(name, plan)
  trace = []
  [:ok, send(name, plan, trace), trace]
rescue ArgumentError => e
  [:error, e.message, trace]
end

cases = 0
[nil, false, true, 0, :fail].repeated_permutation(6) do |plan|
  raise plan.inspect unless observe(:source, plan) == observe(:folded, plan)

  cases += 1
end
puts "replays=#{cases}"
