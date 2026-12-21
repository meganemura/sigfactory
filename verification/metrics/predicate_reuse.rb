# frozen_string_literal: true

require_relative "predicate_tree"

# One hypothetical unknown occurrence per complete truth assignment.
module PredicateReuse
  PRELUDE = <<~LEAN
    import PredicateReuse
    open Sigfactory.PredicateTree

    def opportunities (trees : List (Expr × Nat)) : Nat × Nat :=
      trees.foldl (fun acc t =>
        (List.range (2 ^ t.2)).foldl (fun total mask =>
          match decideTree (fun i => some (mask.testBit i)) t.1 with
          | none => panic! "total input failed"
          | some (_, ids) => (total.1 + (t.2 - ids.length), total.2 + t.2)
        ) acc
      ) (0, 0)

    #guard opportunities [(.gate true (.leaf 0) (.leaf 1), 2)] == (2, 8)
  LEAN

  def self.inventory(sources, lines)
    trees = []
    counts = PredicateTree.inventory(sources, lines) do |tree, size|
      raise "enumeration limit" if size > 12
      trees << [size, "(#{tree}, #{size})"]
    end
    trees.group_by(&:first).sort.each do |size, group|
      lines << "#eval (#{size}, opportunities [#{group.map(&:last).join(", ")}])"
    end
    counts
  end
end

if $PROGRAM_NAME == __FILE__
  lines = [PredicateReuse::PRELUDE]
  ConstructorParent.run(ARGV) { PredicateReuse.inventory(_1, lines) }
  SelectorReplay.verify(lines)
end
