# frozen_string_literal: true

require "prism"
require_relative "../lean/selector_replay"

# Only closed synthetic methods in this file are executed.
class FlowFixture
  attr_reader :events

  def initialize
    @events = []
  end

  def write_data = @events << true
  def mark_done = @events << false

  def before(a, b)
    return if a
    return if b
    write_data
    mark_done
  end

  def between(a, b)
    return if a
    write_data
    return if b
    mark_done
  end

  def reversed(a, b)
    if a
      mark_done
      return if b
      write_data
    else
      return if b
    end
  end

  def duplicate(a, b)
    write_data if a
    write_data if b
    mark_done
  end
end

def lower(node)
  case node
  when nil then ".skip"
  when Prism::StatementsNode
    node.body.reverse_each.reduce(".skip") { |tail, stmt| "(.seq #{lower(stmt)} #{tail})" }
  when Prism::ReturnNode
    return ".stop" unless node.arguments
  when Prism::IfNode
    pred = node.predicate
    if pred.is_a?(Prism::LocalVariableReadNode) && (!node.subsequent || node.subsequent.is_a?(Prism::ElseNode))
      index = {a: 0, b: 1}.fetch(pred.name)
      return "(.branch #{index} #{lower(node.statements)} #{lower(node.subsequent&.statements)})"
    end
  when Prism::CallNode
    if !node.receiver && !node.arguments && !node.block
      return "(.emit #{{write_data: true, mark_done: false}.fetch(node.name)})"
    end
  end || raise("unsupported #{node.type}")
end

lines = ["import ReceiptFlow", "open Sigfactory.ReceiptClaim.Flow"]
ast = Prism.parse_file(__FILE__).value
fixture = ast.statements.body.grep(Prism::ClassNode).fetch(0)
counts = Hash.new(0)
%i[before between reversed duplicate].each do |name|
  method = fixture.body.body.find { |n| n.is_a?(Prism::DefNode) && n.name == name }
  term = lower(method.body)
  [false, true].repeated_permutation(2) do |a, b|
    obj = FlowFixture.new
    obj.public_send(name, a, b)
    events = obj.events
    env = "(fun i => if i == 0 then #{a} else #{b})"
    if %i[before between].include?(name)
      reference = name == :before ? "earlier" : "later"
      lines << "#guard trace #{env} #{term} == trace #{env} #{reference}"
    end
    lines << "#guard (trace #{env} #{term}).2 == #{events}"
    [true, false].each { |bit| lines << "#guard visits #{env} #{bit} #{term} == #{events.count(bit)}" }
    counts[if events.uniq.size < events.size
             :repeated
           elsif events.size == 1
             :split
           else
             :paired_or_skipped
           end] += 1
  end
end
SelectorReplay.verify(lines)
p counts
