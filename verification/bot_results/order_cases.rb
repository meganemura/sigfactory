# frozen_string_literal: true

# Run with --env SIGFACTORY_BOT_RESULTS=1: another def answers the call, or a method that the
# def ends in, by a way that the text alone does not say where it is written. Each call gives a value.
CASES = [
  ["a stub in a test", "class Desk\n  def stop! = raise(\"no\")\nend\nclass Till\n  def go\n    desk = Desk.new\n    desk.define_singleton_method(:stop!) { 5 }\n    desk.stop!\n  end\nend\n", "Till.new.go", "Desk#stop!"],
  ["a computed name on one object", "class Desk\n  def stop! = raise(\"no\")\nend\nclass Till\n  def go(name = %w[st op!].join)\n    desk = Desk.new\n    desk.define_singleton_method(name) { 5 }\n    desk.stop!\n  end\nend\n", "Till.new.go", "Desk#stop!"],
  ["an alias over it", "class Desk\n  def five = 5\n  def stop! = raise(\"no\")\n  alias stop! five\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["an alias of it under another name", "class Desk\n  def stop! = raise(\"no\")\n  alias halt! stop!\nend\nclass Till < Desk\n  def halt! = 5\nend\n", "Till.new.halt!", "Desk#halt!"],
  ["a def of the name twice", "class Desk\n  def stop! = raise(\"no\")\nend\nclass Desk\n  def stop! = 5\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a method removed below a parent", "class Base\n  def stop! = 5\nend\nclass Desk < Base\n  def stop! = raise(\"no\")\n  remove_method :stop!\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["the callee is an attribute of a sibling module", "module Has\n  attr_accessor :oops\nend\nmodule Stops\n  def stop! = oops\n  def oops = raise(\"x\")\nend\nclass Desk\n  include Stops\n  include Has\nend\n", "Desk.new.tap { _1.oops = 5 }.stop!", "Stops#stop!"],
  ["the callee is a Struct's member", "module Stops\n  def stop! = oops\n  def oops = raise(\"x\")\nend\nRow = Struct.new(:oops) do\n  include Stops\nend\n", "Row.new(5).stop!", "Stops#stop!"],
  ["the callee is prepended", "module Calm\n  def oops = 5\nend\nclass Desk\n  prepend Calm\n  def stop! = oops\n  def oops = raise(\"x\")\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["the callee is one object's own", "class Desk\n  def stop! = oops\n  def oops = raise(\"x\")\nend\nclass Till\n  def go\n    desk = Desk.new\n    def desk.oops = 5\n    desk.stop!\n  end\nend\n", "Till.new.go", "Desk#stop!"],
  ["the callee is a class method, the caller an instance's", "class Desk\n  def self.oops = raise(\"x\")\n  def oops = 5\n  def stop! = oops\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["the callee is private in a parent, public below", "class Base\n  def stop! = oops\n  private def oops = raise(\"x\")\nend\nclass Desk < Base\n  public def oops = 5\nend\n", "Desk.new.stop!", "Base#stop!"],
  ["the callee takes a block that breaks", "class Desk\n  def stop!(work) = oops(&work)\n  def oops = raise(yield)\n  def go = (stop!(proc { next 5 }) rescue 5)\nend\n", "Desk.new.go", "Desk#go"],
  ["the callee is a refined one", "class Desk\n  def oops = raise(\"x\")\nend\nmodule Calm\n  refine(Desk) { def oops = 5 }\nend\nusing Calm\nclass Desk\n  def stop! = oops\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a loop of two that call each other", "class Desk\n  def ping(n) = n.zero? ? raise(\"x\") : pong(n - 1)\n  def pong(n) = n.zero? ? 5 : ping(n - 1)\nend\n", "Desk.new.ping(1)", "Desk#ping"],
  ["a catch around it that a throw inside meets", "class Desk\n  def stop!(tag) = raise(kept(tag))\n  def kept(tag) = throw(tag, 5)\n  def go = catch(:out) { stop!(:out) }\nend\n", "Desk.new.go", "Desk#go"],
  ["a flip of a condition", "class Desk\n  def stop!(x) = (x and raise(\"x\"))\nend\n", "Desk.new.stop!(false)", "Desk#stop!"],
  ["a while that ends", "class Desk\n  def stop!(x)\n    while x\n      raise \"x\"\n    end\n  end\nend\n", "Desk.new.stop!(false)", "Desk#stop!"],
  ["a block that is never run", "class Desk\n  def stop!(all)\n    all.each { raise \"x\" }\n  end\nend\n", "Desk.new.stop!([])", "Desk#stop!"],
  ["a safe call on self's value", "class Desk\n  def stop!(x)\n    x&.raise(\"x\")\n  end\nend\n", "Desk.new.stop!(nil)", "Desk#stop!"],
  ["an instance_eval's own self", "class Desk\n  def stop! = raise(\"no\")\nend\nclass Till\n  def stop! = 5\n  def go = Desk.new.then { stop! }\nend\n", "Till.new.go", "Till#go"],
  ["a case with an else that goes on", "class Desk\n  def stop!(x)\n    case x\n    when 1 then raise \"x\"\n    when 2 then raise \"y\"\n    else x\n    end\n  end\nend\n", "Desk.new.stop!(3)", "Desk#stop!"],
  ["a pattern with no else", "class Desk\n  def stop!(x)\n    case x\n    in Integer then raise \"x\"\n    else x\n    end\n  end\nend\n", "Desk.new.stop!(\"a\")", "Desk#stop!"],
  ["an unless with no else", "class Desk\n  def stop!(x)\n    unless x\n      raise \"x\"\n    end\n  end\nend\n", "Desk.new.stop!(true)", "Desk#stop!"],
  ["a BEGIN-less defined?", "class Desk\n  def stop! = defined?(raise(\"x\"))\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a default that raises", "class Desk\n  def stop!(x = raise(\"x\")) = x\nend\n", "Desk.new.stop!(5)", "Desk#stop!"],
  ["a raise in a string", "class Desk\n  def stop!(x) = \"\#{x || raise(\"x\")}\"\nend\n", "Desk.new.stop!(5)", "Desk#stop!"]
].freeze
