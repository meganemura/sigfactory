# frozen_string_literal: true

require_relative "selector_replay"

lines = ["import OccurrenceAgreement", "open Sigfactory.OccurrenceAgreement"]
counts = Hash.new(0)
[true, false].product(%i[public protected private], [true, false]).each do |nested, visibility, local|
  inner = Module.new { def method_missing(*) = [4, *super] }
  repeated = Module.new do
    include inner if nested
    def method_missing(*) = [1, *super]
    send(visibility, :method_missing)
  end
  base = Class.new { def method_missing(*) = [3] }
  host = Class.new(base) do
    include repeated
    if local
      def method_missing(*) = [2, *super]
    end
    prepend repeated
  end
  layers = host.ancestors.take_while { _1 != Object }
  ids = {repeated => 1, host => 2, base => 3, inner => 4}.compare_by_identity
  slots = layers.map { _1 == host && !local ? ".miss" : ".body #{ids.fetch(_1)}" }
  rows = layers.map do |layer|
    visible = layer.instance_methods(false).include?(:method_missing)
    "(#{ids.fetch(layer)}, some (.visibility #{visible}))"
  end
  indices = layers.each_index.select { layers[_1].equal?(repeated) }
  raise unless indices.size == 2
  actual = host.new.public_send(:sf_probe)
  targets = actual.each_cons(2).filter_map { |a,b| b if a == 1 }
  raise unless targets.size == 2
  expected = targets.uniq.one? ? "some #{targets.first}" : "none"
  counts[expected] += 1
  lines << "#guard membership [#{rows.join(',')}] 1 == some #{visibility != :private}"
  lines << "#guard nextBody [#{slots.join(',')}] 1 #{indices} == #{expected}"
  indices.zip(targets).each do |i, target|
    lines << "#guard nextBody [#{slots.join(',')}] 1 [#{i}] == some #{target}"
  end
end
lines << "#guard nextBody [.miss, .body 3] 1 [0] == none"
lines << "#guard nextBody [.body 1, .body 3] 1 [] == none"
SelectorReplay.verify(lines)
p counts
