# frozen_string_literal: true

require "prism"
require_relative "../lean/selector_replay"

# Candidate discovery, not a proof of dispatch, aliasing or collection stability.
def nodes(root)
  work = [root]
  work.each { |node| work.concat(node.compact_child_nodes) }
end

def guarded_arrays(source)
  tree = Prism.parse(source)
  raise "invalid source" unless tree.success?
  nodes(tree.value).grep(Prism::DefNode).flat_map do |method|
    next [] unless method.body.is_a?(Prism::StatementsNode)
    statements = method.body.body
    statements.each_with_index.filter_map do |call, index|
      next unless call.is_a?(Prism::CallNode) && call.name == :each && !call.arguments
      input = call.receiver
      next unless input.is_a?(Prism::LocalVariableReadNode) && input.depth.zero?
      writes = statements.take(index).grep(Prism::LocalVariableWriteNode).select { |n| n.name == input.name }
      next unless writes.one? && writes.first.value.is_a?(Prism::ArrayNode)
      items = writes.first.value.elements
      next unless items.all? { |n| n.is_a?(Prism::SymbolNode) || n.is_a?(Prism::HashNode) }
      block = call.block
      next unless block.is_a?(Prism::BlockNode) && block.body.is_a?(Prism::StatementsNode)
      next unless block.parameters.is_a?(Prism::BlockParametersNode)
      params = block.parameters.parameters
      next unless params && params.requireds.one? && params.compact_child_nodes.size == 1
      param = params.requireds.first
      next unless param.is_a?(Prism::RequiredParameterNode)
      local = ->(n) { n.is_a?(Prism::LocalVariableReadNode) && n.depth.zero? && n.name == param.name }
      match = block.body.body.grep(Prism::IfNode).any? do |branch|
        pred = branch.predicate
        next unless pred.is_a?(Prism::CallNode) && pred.name == :is_a? && local.call(pred.receiver)
        next unless pred.arguments&.arguments&.map(&:slice) == ["Symbol"] && branch.statements
        branch.statements.body.flat_map do |expr|
          expr.is_a?(Prism::CallNode) ? [expr, *expr.arguments&.arguments] : []
        end.any? do |send|
          send.is_a?(Prism::CallNode) && %i[send __send__].include?(send.name) &&
            local.call(send.arguments&.arguments&.first)
        end
      end
      next unless match
      refs = nodes(method.body).grep(Prism::LocalVariableReadNode).count { |n| n.name == input.name }
      [items.grep(Prism::SymbolNode).length, refs]
    end
  end
end

fixture = "def run; xs = [:a, {}, :b]; xs.each { |x| if x.is_a?(Symbol); send(x); end }; end"
raise unless guarded_arrays(fixture) == [[2, 1]]
raise unless guarded_arrays(fixture.sub("Symbol", "String")).empty?
raise unless guarded_arrays(fixture.sub("send(x)", "send(other)")).empty?
raise unless guarded_arrays(fixture.sub(":a", "*unknown")).empty?

ARGV.each_with_index do |root, i|
  files = Dir.glob(File.join(root, "{app,lib}/**/*.rb"))
  raise "empty manifest" if files.empty?
  matches = files.flat_map { |file| guarded_arrays(File.read(file)) }
  puts "Corpus #{i}: [symbols, receiver reads] #{matches.tally}"
end

lines = ["import EachSelector", "open Sigfactory.EachSelector Sigfactory.YieldSource"]
[false, true].each do |append|
  xs = [:first, {}, :last]
  snapshots = []
  yielded = []
  xs.each do |x|
    snapshots << xs.map { |v| v.is_a?(Symbol) ? "some #{v.to_s.dump}" : "none" }
    yielded << x.to_s if x.is_a?(Symbol)
    xs << :new if append && x == :first
  end
  rows = snapshots.map { |s| "[#{s.join(",")}]" }
  lines << "#guard names (scan 0 [#{rows.join(",")}]) == #{yielded.inspect}"
  raise unless yielded.include?("new") == append
end
SelectorReplay.verify(lines)
