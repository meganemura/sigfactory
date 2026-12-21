# frozen_string_literal: true

require "prism"
require_relative "../lean/selector_replay"

# A closed fixture language. Only an explicit array of literal reads
# from the sole positional parameter can supply a complete inventory.
def inventory(source)
  tree = Prism.parse(source)
  return unless tree.success?
  items = tree.value.statements.body
  return unless items.one?
  method = items.first
  return unless method.is_a?(Prism::DefNode) && !method.receiver && method.name == :observe
  return unless method.parameters&.slice == "samples"
  return unless method.body.is_a?(Prism::StatementsNode) && method.body.body.one?
  array = method.body.body.first
  return unless array.is_a?(Prism::ArrayNode)
  array.elements.map do |call|
    return unless call.is_a?(Prism::CallNode) && call.name == :[] && !call.block
    receiver = call.receiver
    return unless receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == :samples
    return unless call.arguments&.arguments&.size == 1
    index = call.arguments.arguments.first
    return unless index.is_a?(Prism::IntegerNode) && index.value >= 0
    index.value
  end
end

def evidence(body)
  sites = inventory("def observe(samples)\n#{body}\nend")
  sites ? "(some #{sites})" : "none"
end

lines = ["import ReceiptFlow", "open Sigfactory.ReceiptClaim.Boundary"]
def compare(left, right, result)
  "#guard classify [true,false] [false,false] #{evidence(left)} #{evidence(right)} == #{result}"
end

a = "[samples[0], samples[1]]"
b = "[samples[1], samples[0]]"
lines << compare(a, a, "some true")
lines << compare("[]", "[]", "some false")
lines << compare("[samples[1]]", "[samples[1]]", "some false")
lines << compare(a, b, "none")
lines << compare(a, "[samples[0]]", "none")
lines << compare(a, "[samples[0], samples[1], samples[1]]", "none")
lines << compare("[samples[2]]", "[samples[2]]", "none")
["[samples[i]]", "[samples[-1]]", "[other[0]]", "[*samples]", "[] if enabled",
 "samples.clear\n[]", "[]\nrescue\n[]", "[samples[0, 1]]"].each do |body|
  raise "accepted unsupported caller" unless evidence(body) == "none"
  lines << compare(body, body, "none")
end
created = '("save", .created)'
exited = '("save", .exited)'
labels = "[#{created}, #{exited}]"
duplicate = "[#{created}, #{created}]"
[[labels, labels, "some false"], [labels, "[#{exited}, #{created}]", "none"],
 [duplicate, duplicate, "none"], [labels, "[#{created}]", "none"]].each do |left, right, expected|
  lines << "#guard labeled [true,true] [true,true] #{left} #{right} #{evidence(a)} #{evidence(a)} == #{expected}"
end
SelectorReplay.verify(lines)
puts "#{lines.length - 2} caller pairs checked"
