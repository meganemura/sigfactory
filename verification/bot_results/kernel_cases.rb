# frozen_string_literal: true

# Run with --env SIGFACTORY_BOT_RESULTS=1: a def that ends in `raise` or `fail`, on an object
# for which the name is not Kernel's. Each call gives its caller a value.
CASES = [
  ["an OpenStruct with a field named fail", "require \"ostruct\"\nclass Row < OpenStruct\n  def stop! = fail\nend\n", "Row.new(fail: 5).stop!", "Row#stop!"],
  ["an OpenStruct below another class", "require \"ostruct\"\nclass Base < OpenStruct\nend\nclass Row < Base\n  def stop! = fail\nend\n", "Row.new(fail: 5).stop!", "Row#stop!"],
  ["a WeakRef to an object with its own raise", "require \"weakref\"\nclass Alarm\n  def ring = 5\nend\nclass Work < WeakRef\n  def stop! = raise(\"x\")\nend\n", "Work.new(Struct.new(:raise) { def raise(*) = 5 }.new(5)).stop!", "Work#stop!"],
  ["a DelegateClass", "require \"delegate\"\nclass Alarm\n  def ring = 5\nend\nclass Work < DelegateClass(Alarm)\n  def stop! = fail\nend\n", "Work.new(Struct.new(:fail).new(5)).stop!", "Work#stop!"],
  ["a module in a delegator", "require \"delegate\"\nmodule Stops\n  def stop! = fail\nend\nclass Work < SimpleDelegator\n  include Stops\nend\n", "Work.new(Struct.new(:fail).new(5)).stop!", "Stops#stop!"],
  ["a module that extends an object, in the text", "module Stops\n  def stop! = raise(\"x\")\nend\nclass Desk\n  def go = Thread.new { 1 }.tap(&:join).extend(Stops).stop!\nend\n", "Desk.new.go", "Stops#stop!"],
  ["a module included in Thread by a send", "module Stops\n  def stop! = raise(\"x\")\nend\nThread.include(Stops)\n", "Thread.new { 1 }.tap(&:join).stop!", "Stops#stop!"],
  ["a class body's name from a list, a parent's", "FIELDS = %i[name fail].freeze\nclass Base\n  attr_reader(*FIELDS)\n  def initialize = @fail = 5\nend\nclass Desk < Base\n  def stop! = fail\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a class body's name from a list, its own", "FIELDS = %i[name fail].freeze\nclass Desk\n  attr_reader(*FIELDS)\n  def initialize = @fail = 5\n  def stop! = fail\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a class below a Struct from a list", "FIELDS = %i[name fail].freeze\nclass Row < Struct.new(*FIELDS)\n  def stop! = fail\nend\n", "Row.new(1, 5).stop!", "Row#stop!"],
  ["a class below a Data from a list", "FIELDS = %i[name fail].freeze\nclass Row < Data.define(*FIELDS)\n  def stop! = fail\nend\n", "Row.new(name: 1, fail: 5).stop!", "Row#stop!"],
  ["a forwarded name", "require \"forwardable\"\nclass Desk\n  extend Forwardable\n  def_delegators :@row, :size, :fail\n  def initialize = @row = Struct.new(:fail).new(5)\n  def stop! = fail\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a forwarded name under another", "require \"forwardable\"\nclass Desk\n  extend Forwardable\n  def_delegator :@row, :first, :fail\n  def initialize = @row = [5]\n  def stop! = fail\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["an alias of the name", "class Desk\n  def five(*) = 5\n  alias fail five\n  def stop! = fail(\"x\")\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["an alias_method of the name", "class Desk\n  def five(*) = 5\n  alias_method \"raise\", :five\n  def stop! = raise(\"x\")\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["define_method of a computed name", "class Desk\n  %w[ra fa].zip(%w[ise il]).each { |a, b| define_method(a + b) { |*| 5 } }\n  def stop! = raise(\"x\")\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["one object's own fail", "class Desk\n  def stop! = fail\nend\nclass Till\n  def go\n    desk = Desk.new\n    def desk.fail = 5\n    desk.stop!\n  end\nend\n", "Till.new.go", "Desk#stop!"],
  ["one object's own fail by singleton_class", "class Desk\n  def stop! = fail\nend\nclass Till\n  def go\n    desk = Desk.new\n    desk.singleton_class.attr_accessor(:fail)\n    desk.fail = 5\n    desk.stop!\n  end\nend\n", "Till.new.go", "Desk#stop!"],
  ["a refinement of Kernel's name", "module Calm\n  refine(Object) { def raise(*) = 5 }\nend\nusing Calm\nclass Desk\n  def stop! = raise(\"x\")\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["Kernel opened", "module Kernel\n  def fail(*) = 5\nend\nclass Desk\n  def stop! = fail(\"x\")\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a def at the top", "def fail(*) = 5\nclass Desk\n  def stop! = fail(\"x\")\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a class method and a scope-like def", "class Desk\n  class << self\n    attr_accessor :fail\n    def stop! = fail\n  end\nend\n", "(Desk.fail = 5; Desk.stop!)", "Desk.stop!"],
  ["a class method that a class below shadows", "class Desk\n  def self.stop! = fail\nend\nclass Till < Desk\n  def self.fail = 5\nend\n", "Till.stop!", "Desk.stop!"],
  ["a class method on a class that extends from a list", "module Calm\n  def fail = 5\nend\nMODS = [Calm].freeze\nclass Desk\n  MODS.each { extend(_1) }\n  def self.stop! = fail\nend\n", "Desk.stop!", "Desk.stop!"],
  ["an include from a list", "module Calm\n  def fail = 5\nend\nMODS = [Calm].freeze\nclass Desk\n  MODS.each { include(_1) }\n  def stop! = fail\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["Module.new in a class body", "class Desk\n  include(Module.new { def fail = 5 })\n  def stop! = fail\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["Class.new above", "class Desk < Class.new { def fail = 5 }\n  def stop! = fail\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["Class.new below", "class Desk\n  def stop! = fail\nend\nTill = Class.new(Desk) { attr_reader :fail }\n", "Till.new.tap { _1.instance_variable_set(:@fail, 5) }.stop!", "Desk#stop!"]
].freeze
