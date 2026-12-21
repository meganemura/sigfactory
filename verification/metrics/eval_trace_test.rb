# frozen_string_literal: true

require "active_record"
require_relative "eval_trace"

class TraceModel < ActiveRecord::Base
  def self.install
    class_eval("def x; end; def x?; end; def x=(v); end")
  end
end

def record
  path, line = TraceModel.method(:install).source_location
  trace = EvalTrace.new("TraceModel", path, line + 1)
  trace.observe { TraceModel.install }
  trace
end

trace = record
raise trace.events.inspect unless trace.matches?(3)
raise if trace.matches?(2)

class TraceModel
  def self.method_added(name)
    @seen = name
    super
  end
end

raise if record.matches?(3)
raise unless TraceModel.instance_variable_get(:@seen) == :x=
raise if EvalTrace.new("TraceModel", __FILE__, 0).matches?(3)
puts ActiveRecord.version

class TraceModel
  def self.method_added(name)
    raise ArgumentError if name == :x?
  end
end

path, line = TraceModel.method(:install).source_location
partial = EvalTrace.new("TraceModel", path, line + 1)
begin
  partial.observe { TraceModel.install }
  raise "hook did not run"
rescue ArgumentError
  raise unless partial.events.include?(:raised) && !partial.matches?(3)
end
