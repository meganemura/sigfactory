# frozen_string_literal: true

require "active_support/code_generator"
require_relative "selector_replay"

module ObservationReplay
  extend self

  def build(namespace, model, expression)
    owner = Class.new do
      define_method(:model) { model }
      def scoping = yield
    end
    ActiveSupport::CodeGenerator.batch(owner, __FILE__, __LINE__) do |gen|
      gen.define_cached_method(:relay, namespace: namespace) do |batch|
        batch << "def relay(...); scoping { #{expression} }; end"
      end
    end
    owner.new
  end

  def code(method)
    RubyVM::InstructionSequence.of(method)
  end

  def closure(value)
    Class.new { define_method(:relay) { value } }.new
  end

  def run
    model = Class.new { def relay(n) = n + 1 }.new
    model.singleton_class
    target = model.public_method(:relay)
    ns = Object.new
    # Fresh namespace and a known literal def establish the reference.
    baseline = build(ns, model, "model.relay(...)")
    reference = baseline.public_method(:relay)
    pin = code(reference) or raise
    lines = ["import DelegationObservation", "open Sigfactory.DelegationObservation",
             "def pins : Sigfactory.GeneratedDelegation.Pins := ⟨0,1,2,3,4⟩"]
    compare = lambda do |obj, expected|
      actual = begin
        obj.public_method(:relay)
      rescue NameError
        nil
      end
      same = actual && actual.original_name == :relay && SelectorReplay.enters?(pin, actual, 2)
      model_same = model.public_method(:relay) == target
      original = same ? "[some (.body 1)]" : "[none]"
      dest = model_same ? "[some (.body 4)]" : "[none]"
      raise unless !!(same && model_same) == expected
      lines << "#guard confirmed pins ⟨.named,#{original},[],[],#{dest}⟩ == #{expected}"
    end

    shared = build(ns, model, "999")
    different = build(Object.new, model, "999")
    raise unless shared.method(:relay).source_location == different.method(:relay).source_location
    raise unless shared.relay(2) == 3 && different.relay(2) == 999
    compare.call(shared, true)
    compare.call(different, false)
    compare.call(build(Object.new, model, "model.relay(...)"), false)
    shared.define_singleton_method(:relay) { |n| n }
    compare.call(shared, false)
    shared.singleton_class.remove_method(:relay)
    compare.call(shared, true)
    model.define_singleton_method(:relay) { |n| n + 10 }
    raise unless shared.relay(2) == 12
    compare.call(shared, false)
    model.singleton_class.remove_method(:relay)
    compare.call(shared, true)
    shared.singleton_class.undef_method(:relay)
    compare.call(shared, false)
    a, b = [1, 2].map { closure(_1) }
    raise unless SelectorReplay.enters?(code(a.method(:relay)), b.method(:relay)) && a.relay != b.relay
    SelectorReplay.verify(lines)
    puts "#{lines.size - 3} observations and closure counterexample passed"
  end
end

ObservationReplay.run if $PROGRAM_NAME == __FILE__
