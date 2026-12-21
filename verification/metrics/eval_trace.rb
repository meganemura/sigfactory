# frozen_string_literal: true

# Load before the target definition. Observe only the named class and
# lexical site. Never install a callback on the class being measured.
class EvalTrace
  attr_reader :events

  def initialize(target, path, line)
    @events = []
    @trace = TracePoint.new(:call, :c_call, :return, :c_return, :raise) do |t|
      next unless Module === t.self && Module.instance_method(:name).bind_call(t.self) == target

      if t.event == :raise
        @events << :raised if @active
        next
      end

      if t.callee_id == :class_eval && t.path.end_with?(path) && t.lineno == line
        @active = %i[call c_call].include?(t.event)
        @events << [t.event, t.method_id, t.defined_class.equal?(Module)]
      elsif @active && t.callee_id == :method_added
        @events << [t.event, t.method_id, t.defined_class.equal?(Module)]
      end
    end
  end

  def observe(&block)
    @trace.enable(&block)
  end

  def matches?(count)
    count.positive? && events == [[:c_call, :class_eval, true],
      *([[:c_call, :method_added, true], [:c_return, :method_added, true]] * count),
      [:c_return, :class_eval, true]]
  end
end
