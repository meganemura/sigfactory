# frozen_string_literal: true

# Require before loading the application. Only record normal native
# returns followed by a Ruby method entry on the caller's own receiver.
module InputProbe
  BASE = [Array.instance_method(:join), String.instance_method(:strip),
          String.instance_method(:gsub)].freeze
  module_function

  def first_owner(receiver)
    receiver.singleton_class.ancestors[1]
  rescue TypeError
    # Interned frozen strings cannot acquire an eigenclass.
    receiver.class.ancestors.first if receiver.instance_of?(String) && receiver.frozen?
  end

  def capture(call)
    file, = call.source_location
    pending = nil
    edges = []
    trace = TracePoint.new(:c_return, :call) do |tp|
      if tp.event == :c_return
        next unless tp.path == file
        pending = nil
        base = BASE.find { _1.owner == tp.defined_class && _1.name == tp.method_id }
        next unless base && base.source_location.nil? && tp.callee_id == base.name &&
                    tp.self.method(base.name).unbind == base && first_owner(tp.self) == base.owner
        next unless tp.return_value.instance_of?(String)
        pending = [tp.return_value, tp.lineno, "#{base.owner}##{base.name}"]
      elsif pending
        value, line, producer = pending
        pending = nil
        next unless tp.self.equal?(call.receiver) && tp.parameters.size == 1
        kind, name = tp.parameters.first
        next unless kind == :req && name && tp.callee_id == tp.method_id
        argument = tp.binding.local_variable_get(name)
        next unless value.equal?(argument)
        edges << { caller: call.name, callee: tp.method_id, producer: producer, line: line,
                   returned: value.object_id, argument: argument.object_id }
      end
    end
    result = trace.enable(target_thread: Thread.current) { yield }
    [result, edges]
  end
end
