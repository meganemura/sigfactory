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
lines = ["import ReflectionEdit", "open Sigfactory.ReflectionEdit"]
counts = Hash.new(0)
%i[public private protected absent].product([false, true], %i[keep swap redirect]).each do |mode, answer, edit|
  base = Class.new do
    private def method_missing(name, *)
      return :fallback if name == :sf_probe
      super
    end
  end
  first = base.new
  unless mode == :absent
    first.singleton_class.class_eval do
      def sf_probe = :direct
      send(mode, :sf_probe)
    end
  end
  other = base.new
  other.define_singleton_method(:sf_probe) { :redirect } if edit == :redirect
  recorder = klass.new(first)
  invoked = 0
  first.define_singleton_method(:respond_to_missing?) do |name, include_private|
    raise unless name == :sf_probe && !include_private
    invoked += 1
    recorder.delegate = other unless edit == :keep
    answer
  end
  result = begin
    recorder.public_send(:sf_probe)
  rescue NoMethodError => e
    raise unless e.receiver.equal?(recorder) && e.name == :sf_probe
    :parent
  end
  raise unless invoked == (mode == :public ? 0 : 1)
  counts[result] += 1
  id = recorder.delegate.equal?(first) ? 1 : 2
  before = mode == :absent ? "[]" : "[.body #{mode == :public} 1]"
  initial = "⟨1, #{before}, [.body 3]⟩"
  after = {keep: initial, redirect: "⟨2, [.body true 2], [.body 3]⟩", swap: "⟨2, [], [.body 3]⟩"}.fetch(edit)
  step = {parent: ".parent", direct: ".send (.invoke 1)", redirect: ".send (.invoke 2)",
    fallback: ".send (.missing (some 3))"}.fetch(result)
  lines << "#guard observe (guard #{initial} ⟨#{answer}, #{after}⟩) == (#{id}, #{step})"
end
# Change only the hook on the same delegate. The fallback body stays put.
obj = Object.new
obj.define_singleton_method(:method_missing) { |name, *| name == :sf_probe ? :fallback : super(name) }
recorder = klass.new(obj)
handler = obj.method(:method_missing)
[false, true, false].each do |answer|
  obj.define_singleton_method(:respond_to_missing?) { |name, *| name == :sf_probe && answer }
  result = begin
    recorder.public_send(:sf_probe)
  rescue NoMethodError => e
    raise unless e.receiver.equal?(recorder) && e.name == :sf_probe
    :parent
  end
  raise unless handler == obj.method(:method_missing)
  step = {parent: ".parent", fallback: ".send (.missing (some 3))"}.fetch(result)
  state = "⟨1, [], [.body 3]⟩"
  lines << "#guard observe (guard #{state} ⟨#{answer}, #{state}⟩) == (1, #{step})"
end
SelectorReplay.verify(lines)
p counts
