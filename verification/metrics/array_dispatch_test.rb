# frozen_string_literal: true

require_relative "../lean/selector_replay"

BASE = [Array.instance_method(:empty?), Array.instance_method(:each),
        Array.instance_method(:last), String.instance_method(:==)].freeze

# Synthetic fixtures use public methods without refinements. Snapshot only
# the prefix through the first owner. An unobserved suffix is deliberate.
def snapshot(receiver, id)
  base = BASE.fetch(id)
  chain = receiver.singleton_class.ancestors
  actual = receiver.public_method(base.name)
  depth = chain.index(actual.owner) or raise "owner absent"
  same = actual == base.bind(receiver)
  path = ["some .miss"] * depth + ["some (.body #{same ? id : id + 4})", "none"]
  ["[#{path.join(', ')}]", same]
end

lines = ["import ArrayDispatch", "open Sigfactory.ArrayDispatch"]
counts = Hash.new(0)
[:singleton, :subclass, :prepend].each do |style|
  16.times do |mask|
    array_class = Class.new(Array)
    key_class = Class.new(String)
    array = array_class.new
    key = key_class.new("k")
    array << key
    receivers = [array, array, array, key]
    receivers.each_with_index do |receiver, id|
      next if mask[id].zero?
      target = case style
               when :singleton then receiver.singleton_class
               when :subclass then receiver.class
               when :prepend
                 mod = Module.new
                 receiver.class.prepend(mod)
                 mod
               end
      target.define_method(BASE[id].name) { |*| false }
    end
    paths, hits = receivers.each_with_index.map { |r, i| snapshot(r, i) }.transpose
    raise [style, mask, hits, paths].inspect unless hits == 4.times.map { |i| mask[i].zero? }
    counts[hits.all?] += 1
    lines << "#guard check #{paths.join(' ')} == #{hits.all?}"
  end
end

4.times do |unknown|
  paths = 4.times.map { |i| "[#{i == unknown ? 'none, ' : ''}some (.body #{i})]" }
  lines << "#guard check #{paths.join(' ')} == false"
end
SelectorReplay.verify(lines)
p counts
