# frozen_string_literal: true

require_relative "callback_root"

module VerifiedChanges
  # Process-local evidence only. Retain UnboundMethod objects across captures.
  class CallbackSnapshot
    Unknown = BehavioralDiff::Unknown
    Entry = Data.define(:name, :body, :positive, :negative)
    Snapshot = Data.define(:controller, :entries)

    def self.guards(cb, slot)
      guards = cb.instance_variable_get(slot)
      raise Unknown, "unknown guard layout" unless guards.is_a?(Array)
      guards.map do |guard|
        raise Unknown, "unsupported guard" unless guard.instance_of?(AbstractController::Callbacks::ActionFilter)
        actions = guard.instance_variable_get(:@actions)
        key = guard.instance_variable_get(:@conditional_key)
        unless %i[only except].include?(key) && actions.is_a?(Set) && actions.all? { _1.is_a?(String) }
          raise Unknown, "unsupported action filter"
        end
        [key, actions.to_a.sort.map { _1.dup.freeze }.freeze].freeze
      end.freeze
    end

    def self.capture(controller)
      entries = controller._process_action_callbacks.map do |cb|
        raise Unknown, "unsupported callback" unless cb.kind == :before && cb.filter.is_a?(Symbol)
        Entry.new(cb.filter, controller.instance_method(cb.filter), guards(cb, :@if), guards(cb, :@unless))
      end
      Snapshot.new(controller, entries.freeze)
    rescue NameError
      raise Unknown, "missing callback method"
    end

    def self.check(old, current, action, effects, summaries: nil)
      raise Unknown, "controller changed" unless old.controller.equal?(current.controller)
      ids = {}
      actions = { action.to_s => 0 }
      encode = lambda do |guards|
        guards.map { |_, names| names.map { |name| actions[name] ||= actions.size } }.inspect
      end
      left, right = [old, current].map do |snap|
        terms = snap.entries.map do |entry|
          id = ids[entry] ||= ids.size
          "⟨#{id}, #{encode.call(entry.positive)}, #{encode.call(entry.negative)}⟩"
        end
        "[#{terms.join(', ')}]"
      end
      same = old == current
      code = +"import #{summaries ? "CallbackBody" : "CallbackSnapshot"}\nopen CallbackRoot CallbackSnapshot\n"
      code << "def old : List Entry := #{left}\ndef current : List Entry := #{right}\n"
      code << "example : reusable old current = #{same} := by decide\n"
      status = :invalidated
      if same
        active = old.entries.select do |entry|
          entry.positive.all? { |_, xs| xs.include?(action.to_s) } &&
            entry.negative.none? { |_, xs| xs.include?(action.to_s) }
        end
        steps = ids.keys.map do |entry|
          effect = effects.fetch(entry.name) { raise Unknown, "missing effect" }
          raise Unknown, "unsupported effect" unless %i[keep set clear halt].include?(effect)
          if summaries
            terms = summaries.fetch(entry.name).map { |id, value| "(#{Integer(id)}, #{!!value})" }
            "(CallbackBody.summary 0 [#{terms.join(', ')}])"
          else
            ".#{effect}"
          end
        end
        status = CallbackRoot.verify_steps(active.map { effects.fetch(_1.name) })
        code << "def fx (i : Nat) : Step := ([#{steps.join(', ')}] : List Step)[i]?.getD .halt\n"
        code << "example : (old.filter (enabled 0)).map Entry.identity = #{active.map { ids.fetch(_1) }.inspect} := by decide\n"
        code << "example : initialized (plan 0 fx old) = #{status == :initialized} := by decide\n"
        code << "def checked := transfer old current (by decide) 0 fx (by decide)\n" if status == :initialized
      end
      Constructor.verify(code, models: %w[CallbackRoot CallbackSnapshot] + (summaries ? ["CallbackBody"] : []))
      status
    end
  end
end
