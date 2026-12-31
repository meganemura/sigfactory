# frozen_string_literal: true

class Label
  def initialize(events, action)
    @events = events
    @action = action
  end

  def to_s
    @events << :convert
    raise ArgumentError if @action == :reject

    "label"
  end
end

def part(action, events)
  events << :evaluate
  raise KeyError if action == :fail

  action == :text ? "text" : Label.new(events, action)
end

def observe(plan)
  events = []
  begin
    result = "#{part(plan[0], events)}#{part(plan[1], events)}#{part(plan[2], events)}"
    [result.class, events]
  rescue KeyError, ArgumentError => e
    [e.class, events]
  end
end

def predict(plan, conversions)
  events = []
  plan.each do |action|
    events << :evaluate
    return [KeyError, events] if action == :fail
    next if action == :text || !conversions

    events << :convert
    return [ArgumentError, events] if action == :reject
  end
  [String, events]
end

counts = Hash.new(0)
%i[text object fail reject].repeated_permutation(3) do |plan|
  actual = observe(plan)
  raise plan.inspect unless actual == predict(plan, true)

  counts[actual.first] += 1
  counts[:different] += 1 unless actual == predict(plan, false)
end
p counts
