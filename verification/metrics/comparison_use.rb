# frozen_string_literal: true

require_relative "safe_argument"
require_relative "../lean/selector_replay"

module ComparisonUse
  def self.context(node, parents)
    frames = []
    while (outer = parents[node])
      case outer
      when Prism::AndNode, Prism::OrNode
        frames << if outer.left.equal?(node)
                    outer.is_a?(Prism::AndNode) ? :and : :or
                  else
                    :right
                  end
      when Prism::StatementsNode
        break unless outer.body.one? && parents[outer].is_a?(Prism::ParenthesesNode)
      when Prism::ParenthesesNode
        # Transparent grouping.
      when Prism::IfNode, Prism::UnlessNode
        return [frames, true] if outer.predicate.equal?(node)
        break
      else break
      end
      node = outer
    end
    [frames, false]
  end

  def self.count(sources, lines)
    rows = []
    SafeArgument.count(sources) do |nodes, parents|
      nodes.select { |n| n.name == :== }.each do |node|
        args = node.arguments&.arguments
        unless args&.one? && !node.block
          rows << :unsupported
          next
        end
        frames, test = context(node, parents)
        view = test ? :test : frames.include?(:or) ? :masked : :value
        rows << [args.first.type, view].join("/")
        next unless args.first.is_a?(Prism::StringNode)
        terms = frames.each_with_index.map do |frame, i|
          frame == :right ? ".right" : "(.left #{frame == :and} (next #{i}))"
        end
        lines << "example (next : Nat → Nat → Obs) (other : Send) (s text : Nat) (events : List Nat) : " \
          "let fs : List Frame := [#{terms.join(", ")}]; let p : Obs := ⟨.returns .nil_, s, events⟩; " \
          "observe #{test} (applyAll fs (step false (nilComparison other (.string text)) p)) " \
          "#{view == :value ? "≠" : "="} observe #{test} (applyAll fs (step true (nilComparison other (.string text)) p)) := by " \
          "dsimp only; simp [ComparisonUse.exact other (.string text) (by simp), masks]"
      end
    end
    rows.tally
  end
end

if $PROGRAM_NAME == __FILE__
  lines = ["import ComparisonUse", "open Sigfactory Sigfactory.ComparisonUse Sigfactory.SafeChain Sigfactory.FallbackEffects"]
  ConstructorParent.run(ARGV) { ComparisonUse.count(_1, lines) }
  SelectorReplay.verify(lines)
end
