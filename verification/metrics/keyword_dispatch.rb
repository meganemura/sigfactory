# frozen_string_literal: true

# Synthetic one-shot fixtures only. Pin before edits, then compare each
# entry while executing the already constructed receiver.
class KeywordDispatch
  def initialize(klass, middle, reader, mutations = [])
    @methods = [:run, middle, reader].to_h do |name|
      body = klass.instance_method(name)
      raise unless body.owner.equal?(klass)

      [name, body]
    end
    @primitives = [*mutations, :[]].to_h do |name|
      body = Hash.instance_method(name)
      raise unless body.owner.equal?(Hash) && body.source_location.nil?

      [name, body]
    end
    @order = [:run, middle, *mutations, reader, :[]]
    @middle = middle
  end

  def replay(obj)
    packet = nil
    entries = []
    trace = TracePoint.new(:call, :c_call) do |event|
      name = event.method_id
      receiver = event.self
      if name == @middle && event.event == :call && !packet
        first = event.parameters.first
        packet = event.binding.local_variable_get(first.last) if first && first.first == :req
      end
      primitive = event.event == :c_call
      body = (primitive ? @primitives : @methods)[name]
      expected = primitive ? packet : obj
      matched = body && expected.equal?(receiver) && body.owner.equal?(event.defined_class) &&
                event.callee_id == name && body.bind(receiver) == Kernel.instance_method(:method).bind_call(receiver, name)
      entries << (matched ? name : nil)
    end
    result = trace.enable(target_thread: Thread.current) { obj.run }
    [result, entries == @order]
  end
end
