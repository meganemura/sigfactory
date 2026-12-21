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
SelectorReplay.verify(lines)
