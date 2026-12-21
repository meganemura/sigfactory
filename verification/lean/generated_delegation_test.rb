# frozen_string_literal: true

# Run outside Bundler with Active Record 8.1.4.1. No app or DB needed.
require "active_record"
require_relative "selector_replay"

module GeneratedReplay
  extend self

  def fixture(name)
    generated = ActiveRecord::Delegation.const_get(:GeneratedRelationMethods).new
    model = Class.new
    model.define_singleton_method(:generate_relation_method) { |id| generated.generate_method(id) }
    model.define_singleton_method(name) { |*args, **kw, &block| [args, kw, block&.call] }
    klass = Class.new do
      include ActiveRecord::Delegation::ClassSpecificRelation
      include generated
      define_method(:model) { model }
      def scoping = yield
    end
    [klass.new, generated]
  end

  def run
    lines = ["import GeneratedDelegation", "open Sigfactory.GeneratedDelegation",
             "def pins : Pins := ⟨1,2,3,4,5⟩"]
    count = 0
    [:relay, :"relay-x"].each do |name|
      named = name == :relay
      phase = named ? ".named" : ".reflective"
      generated_id = named ? 2 : 3
      [0, 1].product([{}, { k: 1 }], [false, true]).each do |n, keys, has_block|
        receiver, mod = fixture(name)
        args = Array.new(n, 7)
        block = has_block ? -> { :yielded } : nil
        raise if mod.method_defined?(name)
        send_pin = receiver.model.method(:public_send)
        target_pin = receiver.model.method(name)
        raise unless send_pin.owner == Kernel && send_pin.source_location.nil?
        first = receiver.public_send(name, *args, **keys, &block)
        raise unless receiver.method(name).owner == mod
        second = receiver.public_send(name, *args, **keys, &block)
        raise unless first == second && first == [args, keys, has_block ? :yielded : nil]
        raise unless receiver.model.method(name) == target_pin && receiver.model.method(:public_send) == send_pin
        count += 1
      end

      # An override demonstrates why even a stable target pin is insufficient.
      proxy, mod = fixture(name)
      proxy.model.define_singleton_method(:public_send) { |_, *args| [:wrapped, args] }
      raise unless proxy.public_send(name, 1) == [:wrapped, [1]]
      raise unless proxy.method(name).owner == mod
      expected = named ? [[1], {}, nil] : [:wrapped, [1]]
      raise unless proxy.public_send(name, 1) == expected

      cold = "⟨.missing,[some .miss],[some (.body 1)],[some (.body 4)],[some (.body 5)]⟩"
      warm = "⟨#{phase},[some (.body #{generated_id})],[none],[some (.body 4)],[some (.body 5)]⟩"
      stale = warm.sub(".body 4", ".body 9")
      [[cold, false], [warm, false], [stale, !named], [cold.sub(".body 4", ".body 9"), true],
       [warm.sub(".body 5", ".body 9"), true], ["#{cold}, #{warm}", false],
       ["#{cold}, #{stale}", !named], ["", true]].each do |rows, keep|
        lines << "#guard retain pins [#{rows}] ⟨[1], []⟩ ⟨2,0,false,0⟩ .hash == #{keep}"
      end
    end
    SelectorReplay.verify(lines)
    puts "Active Record #{ActiveRecord::VERSION::STRING}: #{count} pairs, two overrides, #{lines.size - 3} policy checks"
  end
end

GeneratedReplay.run if $PROGRAM_NAME == __FILE__
