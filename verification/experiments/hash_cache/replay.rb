# frozen_string_literal: true

class Cache
  attr_reader :slot, :runs

  def initialize(seed)
    @slot = seed
    @runs = 0
  end

  def fetch(plan)
    @slot ||= begin
      @runs += 1
      found = {}
      plan.each do |action|
        case action
        when :put then (found[:rows] ||= []) << 1 if Hash === found
        when :replace then found = 7
        when :reset then found = {}
        when :stop then break 7
        when :escape then return 7
        end
      end
      found
    end
  end
end

def predict(seed, plan)
  return [seed, seed, 0] if seed

  stop = plan.index { |a| %i[stop escape].include?(a) } || plan.size
  return [7, seed, 1] if plan[stop] == :escape

  prefix = plan.take(stop)
  last = prefix.rindex { |a| %i[replace reset].include?(a) }
  return [7, 7, 1] if last && prefix[last] == :replace

  n = prefix.drop(last ? last + 1 : 0).count(:put)
  value = n.zero? ? {} : { rows: [1] * n }
  [value, value, 1]
end

counts = Hash.new(0)
%i[put replace reset stop escape].repeated_permutation(5) do |plan|
  [nil, false, {}, 7].each do |seed|
    cache = Cache.new(seed)
    expected, slot, runs = predict(seed, plan)
    first = cache.fetch(plan)
    raise unless [first, cache.slot, cache.runs] == [expected, slot, runs]
    raise if slot && !first.equal?(cache.slot)
    raise if seed && !first.equal?(seed)

    second = cache.fetch(plan)
    raise unless first.equal?(second) && cache.slot == slot
    raise unless cache.runs == (slot ? runs : 2)

    counts[seed ? :hit : slot ? :write : :escape] += 1
    counts[:non_hash] += 1 unless Hash === first
    counts[:non_hash_write] += 1 if !seed && slot && !(Hash === slot)
  end
end
raise unless counts == { write: 3368, hit: 6250, non_hash: 6909, non_hash_write: 902, escape: 2882 }
p counts

# A block parameter can hide the outer binding, whereas a closure can change it.
found = {}
[7].each { |found| found = 8 }
raise unless Hash === found

change = -> { found = 7 }
[1].each { change.call }
raise unless found == 7
