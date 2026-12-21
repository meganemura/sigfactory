# frozen_string_literal: true

require_relative "comparison_use"

module ComparisonEffect
  def self.count(sources, lines)
    rows = []
    SafeArgument.count(sources) do |nodes, parents|
      nodes.each do |node|
        next unless node.name == :== && node.arguments&.arguments&.one? && !node.block
        rhs = node.arguments.arguments.first
        next unless rhs.is_a?(Prism::CallNode)
        frames, test = ComparisonUse.context(node, parents)
        if rhs.arguments || rhs.block || rhs.safe_navigation?
          rows << :unsupported
          next
        end
        terms = frames.map { |frame| frame == :right ? ".right" : "(.left #{frame == :and} suffix)" }
        if frames.all? { |frame| frame == :right }
          rule = test ? :testExact : :valueDiff
          statement = test ? "= observe true (applyAll fs (direct .nil_ s)) ↔ " \
            "(∃ v, rhs.exit = .returns v ∧ v ≠ .nil_) ∧ rhs.state = s ∧ rhs.events = []" :
            "≠ observe false (applyAll fs (direct .nil_ s))"
          lines << "example (rhs : Obs) (s : Nat) : let fs : List Frame := [#{terms.join(", ")}]; " \
            "observe #{test} (applyAll fs (ordinary rhs)) #{statement} := #{rule} rhs s"
        elsif !test && frames == %i[right and]
          rule = :andExact
          lines << "example (rhs : Obs) (s : Nat) (suffix : Nat → Obs) : let fs : List Frame := [#{terms.join(", ")}]; " \
            "applyAll fs (ordinary rhs) = applyAll fs (direct .nil_ s) ↔ " \
            "rhs.exit = .returns .nil_ ∧ rhs.events = [] ∧ suffix rhs.state = direct .nil_ s := andExact rhs s suffix"
        else
          rows << :unsupported
          next
        end
        rows << [rhs.receiver&.type || :implicit, rule].join("/")
      end
    end
    rows.tally
  end
end

if $PROGRAM_NAME == __FILE__
  lines = ["import ComparisonEffect", "open Sigfactory.ComparisonEffect Sigfactory.ComparisonUse Sigfactory.FallbackEffects"]
  ConstructorParent.run(ARGV) { ComparisonEffect.count(_1, lines) }
  SelectorReplay.verify(lines)
end
