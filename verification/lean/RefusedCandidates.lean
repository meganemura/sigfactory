import Candidates

namespace Withdrawal.Candidates

-- The bridge records unavailability by omitting the observed shape.
theorem missingShape (c : Context) (r : Row) (h : r.actual = none) :
    eligible c r = false := by
  simp [eligible, h]

-- Position matters for the last assignment and the first held partial.
-- Removing a refused occurrence preserves both, even with duplicate keys.
theorem refused (c : Context) (before after : List Row) (r : Row)
    (no : eligible c r = false) (k : String) :
    chosen c (before ++ r :: after) k = chosen c (before ++ after) k ∧
    held c (before ++ r :: after) = held c (before ++ after) := by
  constructor
  · simp [chosen, List.find?_append, applies, no]
  · simp [held, no]

theorem neutral (c : Context) (before after : List Row) (r : Row)
    (h : r.actual = none) (g : Graph) (initial : Keys) :
    checks c (before ++ r :: after) g initial =
      checks c (before ++ after) g initial := by
  have no := missingShape c r h
  have pick := fun k => (refused c before after r no k).1
  have parts := (refused c before after r no "").2
  simp only [checks, pick, parts, List.all_append, List.all_cons, no]
  simp

#print axioms neutral
end Withdrawal.Candidates
