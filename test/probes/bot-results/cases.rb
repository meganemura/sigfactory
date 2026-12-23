# frozen_string_literal: true

# Run with --env SIGFACTORY_BOT_RESULTS=1: a def whose every way ends in a raise is typed `bot`, which
# holds no value. In each of these the call gives its caller one all the same.
CASES = [
  ["its block breaks, by yield in the message", "class Desk\n  def stop!(text = nil) = raise(text || yield)\n  def go = stop! { break 5 }\nend\n", "Desk.new.go", "Desk#stop!"],
  ["its block breaks, by a block parameter", "class Desk\n  def stop!(&work) = raise(work.call)\n  def go = stop! { break 5 }\nend\n", "Desk.new.go", "Desk#stop!"],
  ["its block breaks, handed to the error", "class Oops < StandardError\n  def initialize = super(yield)\nend\nclass Desk\n  def stop!(&work) = raise(Oops.new(&work))\n  def go = stop! { break 5 }\nend\n", "Desk.new.go", "Desk#stop!"],
  ["its block breaks, before the raise", "class Desk\n  def stop!\n    yield\n    raise \"x\"\n  end\n  def go = stop! { break 5 }\nend\n", "Desk.new.go", "Desk#stop!"],
  ["its block breaks, in the bot it calls", "class Desk\n  def stop!(&) = stop_now!(&)\n  def stop_now! = raise(yield)\n  def go = stop! { break 5 }\nend\n", "Desk.new.go", "Desk#stop!"],
  ["a BasicObject that answers any call", "class Blank < BasicObject\n  def method_missing(name, *) = name\n  def stop! = raise(\"x\")\nend\n", "Blank.new.stop!", "Blank#stop!"],
  ["a Thread that is over", "class Work < Thread\n  def stop! = raise(\"x\")\nend\n", "begin; work = Work.new { 1 }; work.join; work.stop!; end", "Work#stop!"],
  ["a Fiber that rescues", "class Work < Fiber\n  def stop! = raise(\"x\")\nend\n", "begin; work = Work.new { begin; Fiber.yield; rescue StandardError; 5; end }; work.resume; work.stop!; end", "Work#stop!"],
  ["a module in a class with a raise of its own", "module Stops\n  def stop! = raise(\"x\")\nend\nclass Alarm\n  include Stops\n  def raise(text) = text\nend\n", "Alarm.new.stop!", "Stops#stop!"],
  ["a module in a class whose raise is attr_reader", "module Stops\n  def stop! = fail\nend\nclass Alarm\n  include Stops\n  attr_reader :fail\n  def initialize = @fail = 5\nend\n", "Alarm.new.stop!", "Stops#stop!"],
  ["a Struct with a member named fail", "Row = Struct.new(:fail) do\n  def stop! = fail\nend\n", "Row.new(5).stop!", "Row#stop!"],
  ["a Data with a member named fail", "Row = Data.define(:fail) do\n  def stop! = fail\nend\n", "Row.new(fail: 5).stop!", "Row#stop!"],
  ["a local with the name", "class Desk\n  def stop!(fail = 5) = fail\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a keyword with the name", "class Desk\n  def stop!(fail:) = (fail)\nend\n", "Desk.new.stop!(fail: 1)", "Desk#stop!"],
  ["a subclass that answers", "class Desk\n  def stop! = raise(\"no\")\nend\nclass Till < Desk\n  def stop! = 5\nend\n", "Till.new.stop!", "Desk#stop!"],
  ["a subclass that answers by method_missing", "class Desk\n  def stop! = raise(\"no\")\nend\nclass Till < Desk\n  undef stop!\n  def method_missing(*) = 5\nend\n", "Till.new.stop!", "Desk#stop!"],
  ["one object", "class Desk\n  def stop! = raise(\"no\")\nend\nclass Till\n  def go\n    desk = Desk.new\n    def desk.stop! = 5\n    desk.stop!\n  end\nend\n", "Till.new.go", "Desk#stop!"],
  ["a refinement", "class Desk\n  def stop! = raise(\"no\")\nend\nmodule Calm\n  refine(Desk) { def stop! = 5 }\nend\nusing Calm\n", "Desk.new.stop!", "Desk#stop!"],
  ["a module in front", "module Calm\n  def stop! = 5\nend\nclass Desk\n  prepend Calm\n  def stop! = raise(\"no\")\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a class_eval of a text", "class Desk\n  def stop! = raise(\"no\")\nend\nDesk.class_eval(\"def stop! = 5\")\n", "Desk.new.stop!", "Desk#stop!"],
  ["a jump out of the message", "class Desk\n  def stop!(text) = raise(text.each { |x| throw(:out, x) })\n  def go = catch(:out) { stop!([5]) }\nend\n", "Desk.new.go", "Desk#go"],
  ["a rescue of its own", "class Desk\n  def stop!\n    raise \"x\"\n  rescue\n    5\n  end\nend\n", "Desk.new.stop!", "Desk#stop!"],
  ["a caller that rescues", "class Desk\n  def stop! = raise(\"x\")\n  def go\n    stop!\n  rescue\n    5\n  end\nend\n", "Desk.new.go", "Desk#go"],
  ["a way that goes on", "class Desk\n  def stop!(x)\n    raise \"x\" if x\n  end\nend\n", "Desk.new.stop!(false)", "Desk#stop!"],
  ["a case with no else", "class Desk\n  def stop!(x)\n    case x\n    when 1 then raise \"x\"\n    end\n  end\nend\n", "Desk.new.stop!(2)", "Desk#stop!"],
  ["a method below that answers the one it calls", "class Desk\n  def stop! = oops\n  def oops = raise(\"x\")\nend\nclass Till < Desk\n  def oops = 5\nend\n", "Till.new.stop!", "Desk#stop!"],
  ["a module's method that the class answers", "module Stops\n  def stop! = oops\nend\nclass Desk\n  include Stops\n  def oops = raise(\"x\")\nend\nclass Till\n  include Stops\n  def oops = 5\nend\n", "Till.new.stop!", "Stops#stop!"],
  ["an attribute that answers the one it calls", "class Desk\n  def stop! = oops\n  def oops = raise(\"x\")\nend\nclass Till < Desk\n  attr_accessor :oops\nend\n", "Till.new.tap { _1.oops = 5 }.stop!", "Desk#stop!"],
  ["a class method that extends another raise", "module Calm\n  def raise(x) = x\nend\nclass Desk\n  extend Calm\n  def self.stop! = raise(5)\nend\n", "Desk.stop!", "Desk.stop!"]
].freeze
