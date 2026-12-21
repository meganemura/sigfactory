# frozen_string_literal: true

require_relative "selector_replay"

lines = ["import SharedHandlers", "open Sigfactory.SharedHandlers"]
5.times do |i|
  parent = Class.new do
    private
    define_method(:method_missing) { |name, *| name == :probe ? i : super(name) }
  end
  child = Class.new(parent)
  receiver = child.new
  before = receiver.method(:method_missing).unbind
  value = receiver.public_send(:probe)
  child.prepend(Module.new)
  raise unless receiver.method(:method_missing).unbind == before && receiver.public_send(:probe) == value
  lines << "#guard same [] [] [.inr #{i}] [.inl .miss, .inr #{i}]"
  parent.class_eval do
    private
    define_method(:method_missing) { |name, *| name == :probe ? i + 10 : super(name) }
  end
  raise if receiver.method(:method_missing).unbind == before || receiver.public_send(:probe) == value
  lines << "#guard !same [] [] [.inr #{i}] [.inl .miss, .inr #{i + 10}]"
end
SelectorReplay.verify(lines)
