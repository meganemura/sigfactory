# frozen_string_literal: true

require_relative "predicate_tree"

module PredicateOperand
  def self.kind(node)
    return :field if node.is_a?(Prism::InstanceVariableReadNode)
    return :unsupported unless node.is_a?(Prism::CallNode)
    return :block if node.block
    return :safe_navigation if node.safe_navigation?
    return :arguments if node.arguments
    return :negation if node.name == :! && node.receiver
    node.receiver ? :explicit : :implicit
  end

  def self.inventory(sources, lines)
    kinds = []
    PredicateBodies.count(sources) do |root|
      next unless root.is_a?(Prism::AndNode) || root.is_a?(Prism::OrNode)
      tree = PredicateTree.lower(root, []) { |leaf| kinds << kind(leaf) }
      lines << "example (a b : Nat → Evidence) (v : Sigfactory.ControllerRenders.Value) (xs : List Nat) " \
        "(h : eval (value ∘ a) #{tree} = some (v, xs)) " \
        "(s : ∀ i ∈ xs, branch (b i) = branch (a i)) : " \
        "∃ w, eval (value ∘ b) #{tree} = some (w, xs) ∧ " \
        "Sigfactory.ControllerRenders.truthy w = Sigfactory.ControllerRenders.truthy v := preserve a b #{tree} v xs h s"
    end
    kinds.tally
  end
end

if $PROGRAM_NAME == __FILE__
  lines = ["import PredicateOperand", "open Sigfactory.PredicateTree Sigfactory.PredicateOperand"]
  ConstructorParent.run(ARGV) { PredicateOperand.inventory(_1, lines) }
  SelectorReplay.verify(lines)
end
