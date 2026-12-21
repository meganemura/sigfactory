# frozen_string_literal: true

require "active_record"
require "active_record/migration/command_recorder"
require_relative "../metrics/rails_handlers"
require_relative "selector_replay"

klass = ActiveRecord::Migration::CommandRecorder
file, line = klass.instance_method(:method_missing).source_location
nodes = [Prism.parse_file(file).value]
nodes.each { nodes.concat(_1.compact_child_nodes) }
raise unless nodes.any? { _1.location.start_line == line && RailsHandlers::TEMPLATE === _1 }
lines = ["import RespondBranch", "open Sigfactory.RespondBranch"]
[true, false].product([true, false]).each do |answer, direct|
  delegate = Object.new
  delegate.define_singleton_method(:respond_to?) { |name, *| name == :sf_probe ? answer : super(name) }
  delegate.define_singleton_method(:sf_probe) { :direct } if direct
  delegate.define_singleton_method(:method_missing) { |name, *| name == :sf_probe ? :fallback : super(name) }
  recorder = klass.new(delegate)
  observed = begin
    recorder.public_send(:sf_probe)
  rescue NoMethodError => e
    raise unless e.receiver.equal?(recorder) && e.name == :sf_probe
    :parent
  end
  target = {direct: "(.send (.invoke 1))", fallback: "(.send (.missing (some 2)))", parent: ".parent"}.fetch(observed)
  entries = direct ? "[.body true 1]" : "[]"
  lines << "#guard certify (some #{answer}) #{entries} [some (.body 2)] == some #{target}"
end
lines << "#guard certify none [.body true 1] [] == none"
lines << "#guard certify (some true) [] [none] == none"
SelectorReplay.verify(lines)
puts ActiveRecord::VERSION::STRING
