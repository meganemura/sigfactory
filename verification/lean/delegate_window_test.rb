# frozen_string_literal: true

require "active_record"
require "active_record/migration/command_recorder"
require_relative "selector_replay"
require_relative "../metrics/rails_handlers"

klass = ActiveRecord::Migration::CommandRecorder
file, line = klass.instance_method(:method_missing).source_location
nodes = [Prism.parse_file(file).value]
nodes.each { nodes.concat(_1.compact_child_nodes) }
raise unless nodes.any? { _1.location.start_line == line && RailsHandlers::TEMPLATE === _1 }
lines = ["import DelegateWindow", "open Sigfactory.DelegateWindow"]
initial = "⟨1, [.body true 1], [.body 3]⟩"
edits = {
  visibility: [".lookup [.body false 1]", ".lookup [.body true 1]"],
  override: [".lookup [.body true 2]", ".lookup [.body true 1]"],
  handler: [".handlers [.body 4]", ".handlers [.body 3]"],
  receiver: [".replace ⟨2, [.body true 1], [.body 3]⟩", ".replace #{initial}"]
}
base = Class.new do
  def sf_probe = 1
  private def method_missing(name, *)
    return 3 if name == :sf_probe
    super
  end
end
edits.each do |kind, sequence|
  samples = (0..2).map do |cut|
    original = base.new
    other = base.new
    recorder = klass.new(original)
    reads = 0
    chosen = original
    recorder.define_singleton_method(:delegate) do
      reads += 1
      if reads == 2
        sc = original.singleton_class
        if cut >= 1
          case kind
          when :visibility then sc.send(:private, :sf_probe)
          when :override then original.define_singleton_method(:sf_probe) { 2 }
          when :handler then original.define_singleton_method(:method_missing) { |*| 4 }
          when :receiver then chosen = other
          end
        end
        if cut == 2
          case kind
          when :visibility then sc.send(:public, :sf_probe)
          when :override then sc.send(:remove_method, :sf_probe)
          when :handler then sc.send(:remove_method, :method_missing)
          when :receiver then chosen = original
          end
        end
      end
      chosen
    end
    result = recorder.public_send(:sf_probe)
    raise unless reads == 2
    id = chosen.equal?(original) ? 1 : 2
    route = result == 3 ? ".missing (some 3)" : ".invoke #{result}"
    lines << "#guard key (List.foldl applyEdit #{initial} [#{sequence.take(cut).join(', ')}]) == (#{id}, #{route})"
    [id, result]
  end
  raise unless samples.first == samples.last
  lines << "#guard check #{initial} [#{sequence.join(', ')}] == #{samples.uniq.one?}"
  p [kind, samples]
end

# Complete modeled effects for this fixture. Repeated installations use
# the same implementation. Include every word of length at most three.
pool = {hide: ".lookup [.body false 1]", expose: ".lookup [.body true 1]",
  install: ".handlers [.body 4]", restore: ".handlers [.body 3]"}
replacement = Module.new { private def method_missing(*) = 4 }
probe = lambda do |word|
  obj = base.new
  recorder = klass.new(obj)
  reads = 0
  recorder.define_singleton_method(:delegate) do
    reads += 1
    if reads == 2
      word.each do |op|
        sc = obj.singleton_class
        case op
        when :hide then sc.send(:private, :sf_probe)
        when :expose then sc.send(:public, :sf_probe)
        when :install then sc.define_method(:method_missing, replacement.instance_method(:method_missing))
        when :restore
          sc.send(:remove_method, :method_missing) if obj.method(:method_missing).owner == sc
        when :conditional
          sc.send(:private, :sf_probe) if obj.method(:method_missing).owner == sc
        end
      end
    end
    obj
  end
  recorder.public_send(:sf_probe)
end
words = (0..3).flat_map { pool.keys.repeated_permutation(_1).to_a }
values = words.to_h { |word| [word, probe.call(word)] }
words.each do |word|
  stable = (0..word.length).all? { |n| values.fetch(word.take(n)) == 1 }
  lines << "#guard check #{initial} [#{pool.values_at(*word).join(', ')}] == #{stable}"
end
(0..pool.size).each do |size|
  pool.keys.combination(size) do |subset|
    stable = words.all? { |w| !(w - subset).empty? || values.fetch(w) == 1 }
    lines << "#guard ([#{pool.values_at(*subset).join(', ')}] : List Edit).all (safe #{initial}) == #{stable}"
  end
end
raise unless probe.call([:install]) == 1 && probe.call([:conditional]) == 1
raise unless probe.call([:install, :conditional]) == 4
SelectorReplay.verify(lines)
puts "#{words.size} sequences and #{2**pool.size} pools"
