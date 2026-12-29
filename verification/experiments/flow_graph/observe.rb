# frozen_string_literal: true

# Test-process observer. Record only whether a value refutes a candidate.
# Load before the test runner so its at_exit handler runs first.
require "json"
module FlowObservation
  predictions = JSON.parse(File.read(ENV.fetch("FLOW_INPUT")))
  out = ENV.fetch("FLOW_OUTPUT")
  samples = {}
  record = lambda do |id, value|
    next unless (rows = predictions[id])
    types = value.equal?(nil) ? ["nil"] : [true, false].any? { _1.equal?(value) } ? ["bool", value.to_s] : []
    types.concat(Object.instance_method(:class).bind_call(value).ancestors.filter_map(&:name))
    types << "Mutex" if types.include?("Thread::Mutex") && Mutex.equal?(Thread::Mutex)
    rows.each do |cell, allowed|
      pair = (samples[[cell, id]] ||= [0, 0])
      pair[0] += 1
      if (types & allowed).empty?
        pair[1] += 1
        pair[2] ||= []
        pair[2] << types unless pair[2].include?(types)
      end
    end
  end
  seen = {}
  trace = TracePoint.new(:call, :return, :raise) do |t|
    if t.event == :raise
      seen[Thread.current] = true
      next
    end
    next unless t.path.include?("/app/app/") && t.defined_class.is_a?(Class) && (owner = t.defined_class.name)
    name = t.method_id
    if t.event == :call
      seen[Thread.current] = false
      t.parameters.each do |_, param|
        next unless param && predictions.key?("p:::#{owner}##{name}(#{param})")
        record.call("p:::#{owner}##{name}(#{param})", t.binding.local_variable_get(param))
      end
    elsif !seen[Thread.current] && !$!
      record.call("m:::#{owner}##{name}", t.return_value)
      t.self.instance_variables.each do |var|
        record.call("v:::#{owner}#{var}", t.self.instance_variable_get(var))
      end
    end
  end
  at_exit do
    trace.disable
    File.write(out, JSON.generate(samples.map { |(cell, id), counts| [cell, id, *counts] }))
  end
  trace.enable
end
