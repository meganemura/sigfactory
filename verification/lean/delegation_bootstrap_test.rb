# frozen_string_literal: true

require "active_support/code_generator"
require_relative "selector_replay"

module BootstrapReplay
  extend self
  BODY = "def relay(...)\n  scoping { model.relay(...) }\nend\n"
  SOURCE = ("# frozen_string_literal: true\n" + BODY).freeze

  def install(owner, namespace, source = BODY)
    ActiveSupport::CodeGenerator.batch(owner, __FILE__, __LINE__) do |gen|
      gen.define_cached_method(:relay, namespace: namespace) { |parts| parts << source }
    end
  end

  def capture(owner)
    events = []
    TracePoint.new(:script_compiled) do |event|
      children = []
      event.instruction_sequence.each_child { children << _1 }
      reviewed = event.eval_script == SOURCE && children.one? && children.first.label == "relay"
      events << [children.first, reviewed]
    end.enable(target_thread: Thread.current) { yield }
    method = begin
      owner.public_instance_method(:relay)
    rescue NameError
      return [events, nil]
    end
    # Keep the fixture from entering the forwarded call.
    receiver = owner.new
    def receiver.scoping = nil
    installed = method.bind(receiver) if method.owner == owner && method.original_name == :relay
    [events, installed]
  end

  def run
    lines = ["import DelegationBootstrap", "open Sigfactory.DelegationBootstrap"]
    check = lambda do |owner, expected, &block|
      events, installed = capture(owner, &block)
      # Number the compiled events locally. Only a call entering that
      # compilation gives the installed method the same number.
      match = events.index { |iseq, _| installed && iseq && SelectorReplay.enters?(iseq, installed) }
      hit = events.one? && events.first.last && match == 0
      raise "unexpected capture: #{events.inspect}" unless hit == expected
      rows = events.each_with_index.map { |(_, reviewed), index| "⟨#{index},#{reviewed}⟩" }
      actual = installed ? "(some #{match || events.size})" : "none"
      lines << "#guard (capture [#{rows.join(',')}] #{actual}).isSome == #{expected}"
      events.first.first if hit
    end

    fresh = Class.new
    namespace = Object.new
    pin = check.call(fresh, true) { install(fresh, namespace) }
    warm = Class.new
    check.call(warm, false) { install(warm, namespace) }
    receiver = warm.new
    def receiver.scoping = nil
    raise unless SelectorReplay.enters?(pin, receiver.method(:relay))
    old = Object.new
    install(Class.new, old, "def relay(...); 99; end")
    owner = Class.new
    check.call(owner, false) { install(owner, old) }
    raise unless owner.new.relay == 99
    owner = Class.new
    check.call(owner, false) { install(owner, Object.new, BODY.sub("model.relay", "model.other")) }
    owner = Class.new
    check.call(owner, false) { 2.times { install(owner, Object.new) } }
    owner = Class.new
    check.call(owner, false) do
      install(owner, Object.new)
      owner.define_method(:relay) { 7 }
    end
    owner = Class.new
    check.call(owner, false) do
      install(owner, Object.new)
      owner.send(:private, :relay)
    end
    SelectorReplay.verify(lines)
    puts "#{lines.size - 2} bootstrap decisions passed"
  end
end

BootstrapReplay.run if $PROGRAM_NAME == __FILE__
