# frozen_string_literal: true

require_relative "super_write"
require_relative "../lean/selector_replay"

module ArgumentPlan
  def self.lower(node, ids)
    case node
    when Prism::ConstantReadNode, Prism::LocalVariableReadNode, Prism::StringNode,
         Prism::SymbolNode, Prism::IntegerNode
      "(.value #{ids.push(node.type).size - 1})"
    when Prism::CallNode
      return unless node.receiver && !node.safe_navigation? && !node.block && !node.attribute_write?
      receiver = lower(node.receiver, ids) or return
      args = (node.arguments&.arguments || []).map { |arg| lower(arg, ids) or return }
      list = args.reverse_each.reduce(".empty") { |rest, arg| "(.cons #{arg} #{rest})" }
      "(.send #{receiver} #{list} #{ids.push(:send).size - 1})"
    end
  end

  def self.inventory(sources, lines)
    sizes = []
    SuperWrite.count(sources) do |statements, _|
      statements.grep(Prism::InstanceVariableWriteNode).each do |write|
        next unless write.value.is_a?(Prism::CallNode)
        ids = []
        plan = lower(write.value, ids)
        unless plan
          sizes << :unsupported
          next
        end
        lines << "#guard order #{plan} == #{ids.each_index.to_a}"
        lines << "example (steps : Nat → Action) (r : Result) : eval steps #{plan} r = " \
          "execute r (#{ids.each_index.to_a}.map steps) := flatten steps #{plan} r"
        sizes << ids.size
      end
    end
    sizes.tally
  end
end

if $PROGRAM_NAME == __FILE__
  lines = ["import ArgumentPrefix", "open Sigfactory.ArgumentPrefix Sigfactory.WriteOrder"]
  ConstructorParent.run(ARGV) { ArgumentPlan.inventory(_1, lines) }
  SelectorReplay.verify(lines)
end
