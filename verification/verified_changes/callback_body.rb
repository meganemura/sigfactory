# frozen_string_literal: true

require_relative "callback_snapshot"

module VerifiedChanges
  class CallbackBody < CallbackSnapshot
    # Narrow adapter for CRuby 3.4. Read the captured method, never a
    # potentially edited file at its old source location.
    def self.writes(body, model)
      raise Unknown, "unsupported VM" unless defined?(RubyVM::InstructionSequence)
      seq = RubyVM::InstructionSequence.of(body)&.to_a
      unless seq && seq[0, 3] == ["YARVInstructionSequence/SimpleDataFormat", 3, 4] &&
             seq[9] == :method && seq[10..12].all?(&:empty?) && seq[13].is_a?(Array)
        raise Unknown, "unsupported callback frame"
      end
      ops = seq[13].reject { _1.is_a?(Integer) || %i[RUBY_EVENT_LINE RUBY_EVENT_CALL RUBY_EVENT_RETURN].include?(_1) }
      raise Unknown, "unsupported exit" unless ops.pop == [:leave]
      return [] if ops == [[:putnil]]
      result = []
      until ops.empty?
        op = ops.shift
        if op == [:putnil]
          value = false
        elsif op == [:opt_getconstant_path, [model]] &&
              ops.shift == [:opt_send_without_block, { mid: :new, flag: 16, orig_argc: 0 }]
          value = true
        else
          raise Unknown, "unsupported expression"
        end
        final = ops.size == 2
        raise Unknown, "unexpected stack" if final && ops.shift != [:dup]
        store = ops.shift
        unless store.is_a?(Array) && store.size == 3 && store.first == :setinstancevariable &&
               store[1].is_a?(Symbol) && store[2].is_a?(Integer) && final == ops.empty?
          raise Unknown, "unsupported write"
        end
        result << [store[1], value]
      end
      raise Unknown, "empty instruction stream" if result.empty?
      result
    end

    def self.infer(old, current, action, field:, model:)
      return check(old, current, action, {}) unless old == current
      ids = { field => 0 }
      effects = {}
      summaries = {}
      old.entries.each do |entry|
        assignments = writes(entry.body, model)
        last = assignments.reverse.assoc(field)
        effects[entry.name] = last ? (last.last ? :set : :clear) : :keep
        summaries[entry.name] = assignments.map { |key, value| [ids[key] ||= ids.size, value] }
      end
      check(old, current, action, effects, summaries: summaries)
    end
  end
end
