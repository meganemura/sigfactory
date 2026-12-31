# frozen_string_literal: true

class Probe
  attr_reader :calls

  def initialize
    @calls = 0
  end

  def to_ary
    @calls += 1
    [:converted]
  end
end

def produce(early, value)
  return yield(value) if early

  [:row]
end

def guarded(early, value)
  prepared = produce(early, value) { |v| v } or return :stopped
  first, = prepared
  first
end

values = { nil => nil, false => false, row: [:row], other: Probe.new }
guard = Hash.new(0)
values.each_value do |value|
  [true, false].each do |early|
    result = guarded(early, value)
    expected = early ? value : [:row]
    raise unless result == (expected ? (Probe === expected ? :converted : :row) : :stopped)

    guard[result] += 1
  end
end
p guard

counts = Hash.new(0)
probe = values.fetch(:other)
values.values.repeated_permutation(4) do |initial, a, b, c|
  cached = initial
  model = initial
  calls = 0
  read = lambda do |fresh|
    first, = cached ||= produce(true, fresh) { |v| calls += 1; v }
    first
  end
  [a, b, c].each do |fresh|
    hit = !!model
    model = fresh unless hit
    before = probe.calls
    prior = calls
    actual = read.call(fresh)
    raise unless calls - prior == (hit ? 0 : 1)
    raise unless cached.equal?(model)
    raise unless probe.calls - before == (model.equal?(probe) ? 1 : 0)
    expected = case model
               when Probe then :converted
               when Array then :row
               else model
               end
    raise unless actual == expected

    counts[[hit ? :hit : :miss, model.equal?(probe) ? :converted : :plain]] += 1
  end
end
p counts
