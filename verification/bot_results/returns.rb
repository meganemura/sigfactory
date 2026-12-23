# frozen_string_literal: true

# Defs whose text passes points 2 and 3 of the paper rule (every path ends
# in a bare `raise` or `fail`, or in a call on self of such a def, with no
# rescue, ensure, retry, break, next, throw, or catch), whose call gives a
# value all the same. A small reader of those two points says of each text
# that it passes them, and Ruby says that the call gave a value.
#
#   ruby returns.rb
require "prism"
STOPS = [Prism::RescueNode, Prism::RescueModifierNode, Prism::EnsureNode, Prism::RetryNode, Prism::BreakNode, Prism::NextNode].freeze
def ends?(node, ends)
  case node
  when Prism::StatementsNode then node.body.any? { ends?(_1, ends) }
  when Prism::IfNode then !node.subsequent.nil? && ends?(node.statements, ends) && ends?(node.subsequent, ends)
  when Prism::UnlessNode then !node.else_clause.nil? && ends?(node.statements, ends) && ends?(node.else_clause, ends)
  when Prism::ElseNode, Prism::ParenthesesNode, Prism::BeginNode then ends?(node.is_a?(Prism::ParenthesesNode) ? node.body : node.statements, ends)
  when Prism::CallNode then (node.receiver.nil? && node.block.nil? && %i[raise fail].include?(node.name)) || ((node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && ends.include?(node.name))
  else false
  end
end
def passing(text)
  defs = Prism.parse(text).value.breadth_first_search_all { _1.is_a?(Prism::DefNode) }
  names = []
  loop do
    more = defs.reject { names.include?(_1.name) }.select { |fn| fn.body && !fn.breadth_first_search { |n| STOPS.any? { |kind| n.is_a?(kind) } || (n.is_a?(Prism::CallNode) && %i[throw catch callcc].include?(n.name)) || n.is_a?(Prism::ReturnNode) } && ends?(fn.body, names) }
    return names if more.empty?

    names.concat(more.map(&:name))
  end
end
WAYS = {
  "its block breaks, by yield in the message" => "class Desk\n  def stop!(text = nil) = raise(text || yield)\n  def go = stop! { break 5 }\nend\nDesk.new.go",
  "its block breaks, by a block parameter" => "class Desk\n  def stop!(&work) = raise(work.call)\n  def go = stop! { break 5 }\nend\nDesk.new.go",
  "its block breaks, handed to the error" => "class Oops < StandardError\n  def initialize = super(yield)\nend\nclass Desk\n  def stop!(&work) = raise(Oops.new(&work))\n  def go = stop! { break 5 }\nend\nDesk.new.go",
  "its block breaks, before the raise" => "class Desk\n  def stop!\n    yield\n    raise \"x\"\n  end\n  def go = stop! { break 5 }\nend\nDesk.new.go",
  "its block breaks, in the bot it calls" => "class Desk\n  def stop!(&) = stop_now!(&)\n  def stop_now! = raise(yield)\n  def go = stop! { break 5 }\nend\nDesk.new.go",
  "a BasicObject that answers any call" => "class Blank < BasicObject\n  def method_missing(name, *) = name\n  def stop! = raise(\"x\")\nend\nBlank.new.stop!",
  "a delegator whose target answers raise" => "require \"delegate\"\nclass Alarm\n  def raise(text) = text\nend\nclass Desk < SimpleDelegator\n  def stop! = raise(\"x\")\nend\nDesk.new(Alarm.new).stop!",
  "a Thread that is over" => "class Work < Thread\n  def stop! = raise(\"x\")\nend\nwork = Work.new { 1 }\nwork.join\nwork.stop!.nil? ? 5 : 6",
  "a Fiber that rescues" => "class Work < Fiber\n  def stop! = raise(\"x\")\nend\nwork = Work.new { begin; Fiber.yield; rescue StandardError; 5; end }\nwork.resume\nwork.stop!",
  "a module in a class with a raise of its own" => "module Stops\n  def stop! = raise(\"x\")\nend\nclass Alarm\n  include Stops\n  def raise(text) = text\nend\nAlarm.new.stop!",
  "a module in a class whose raise is attr_reader" => "module Stops\n  def stop! = fail\nend\nclass Alarm\n  include Stops\n  attr_reader :fail\n  def initialize = @fail = 5\nend\nAlarm.new.stop!",
  "a Struct with a member named fail" => "Row = Struct.new(:fail) do\n  def stop! = fail\nend\nRow.new(5).stop!",
  "a Data with a member named fail" => "Row = Data.define(:fail) do\n  def stop! = fail\nend\nRow.new(fail: 5).stop!",
  "a local with the name" => "class Desk\n  def stop!(fail = 5) = fail\nend\nDesk.new.stop!",
  "a keyword with the name" => "class Desk\n  def stop!(fail:) = (fail)\nend\nDesk.new.stop!(fail: 5)",
  "a subclass that answers" => "class Desk\n  def stop! = raise(\"no\")\nend\nclass Till < Desk\n  def stop! = 5\nend\nTill.new.stop!",
  "a subclass that answers by method_missing" => "class Desk\n  def stop! = raise(\"no\")\nend\nclass Till < Desk\n  undef stop!\n  def method_missing(*) = 5\nend\nTill.new.stop!",
  "one object" => "class Desk\n  def stop! = raise(\"no\")\nend\ndesk = Desk.new\ndef desk.stop! = 5\ndesk.stop!",
  "a refinement" => "class Desk\n  def stop! = raise(\"no\")\nend\nmodule Calm\n  refine(Desk) { def stop! = 5 }\nend\nusing Calm\nDesk.new.stop!",
  "a module in front" => "module Calm\n  def stop! = 5\nend\nclass Desk\n  prepend Calm\n  def stop! = raise(\"no\")\nend\nDesk.new.stop!",
  "a class_eval of a text" => "class Desk\n  def stop! = raise(\"no\")\nend\nDesk.class_eval(\"def stop! = 5\")\nDesk.new.stop!",
  "a safe call on nil" => "class Desk\n  def stop! = raise(\"no\")\nend\ndesk = nil\ndesk&.stop!\n5",
  "an exception that jumps" => "class Oops\n  def exception(*) = throw(:out, 5)\nend\nclass Desk\n  def stop! = raise(Oops.new)\nend\ncatch(:out) { Desk.new.stop!; 6 }",
  "a proc that returns" => "class Desk\n  def stop!(work) = raise(work.call)\n  def go = (stop!(proc { return 5 }); 6)\nend\nDesk.new.go",
  "a lambda that is given" => "class Desk\n  def stop!(work) = raise(work.call)\n  def go = (stop!(-> { return 5 }) rescue 7)\nend\nDesk.new.go",
  "a block that is a method's own argument" => "class Desk\n  def stop!(all) = raise(all.map { |x| x }.first)\n  def go = (stop!([\"a\"]) rescue 7)\nend\nDesk.new.go"
}.freeze
SELVES = { "stop!" => %w[stop! go] }.freeze
WAYS.each do |name, text|
  value = begin
    IO.popen([RbConfig.ruby, "-W0", "-e", "p((#{text.lines.last}))".then { |last| "#{text.lines[0..-2].join}#{last}" }], err: File::NULL, &:read).strip
  end
  passes = passing(text).include?(:stop!)
  puts format("%-10s %-9s %s", passes ? "passes 2, 3" : "is out", value.empty? ? "raised" : "gave #{value}", name)
end
