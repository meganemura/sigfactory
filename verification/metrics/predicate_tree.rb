# frozen_string_literal: true

require_relative "predicate_bodies"
require_relative "../lean/selector_replay"

# Number occurrences separately. Everything outside the short-circuit
# operators is an opaque leaf requiring independent evaluation evidence.
module PredicateTree
  def self.lower(node, leaves, &visit)
    case node
    when Prism::AndNode, Prism::OrNode
      "(.gate #{node.is_a?(Prism::AndNode)} #{lower(node.left, leaves, &visit)} #{lower(node.right, leaves, &visit)})"
    when Prism::ParenthesesNode
      raise "unsupported grouping" unless node.body.is_a?(Prism::StatementsNode) && node.body.body.one?
      lower(node.body.body.first, leaves, &visit)
    else
      visit&.call(node)
      leaves << node.type
      "(.leaf #{leaves.size - 1})"
    end
  end

  def self.inventory(sources, lines)
    sizes = []
    PredicateBodies.count(sources) do |node|
      next unless node.is_a?(Prism::AndNode) || node.is_a?(Prism::OrNode)
      leaves = []
      tree = lower(node, leaves)
      yield tree, leaves.size if block_given?
      lines << "example (env : Nat → Option Sigfactory.ControllerRenders.Value) : " \
        "decideTree (fun i => (env i).map Sigfactory.ControllerRenders.truthy) #{tree} = " \
        "(eval env #{tree}).map project := correct env #{tree}"
      sizes << leaves.size
    end
    sizes.tally
  end
end

if $PROGRAM_NAME == __FILE__
  lines = ["import PredicateTree", "open Sigfactory.PredicateTree"]
  ConstructorParent.run(ARGV) { PredicateTree.inventory(_1, lines) }
  SelectorReplay.verify(lines)
end
