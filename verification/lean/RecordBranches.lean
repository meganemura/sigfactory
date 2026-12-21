import RecordHistory

namespace Sigfactory.RecordBranches
open RecordHistory RecordMerge RecordWidth KeywordTransfer

def join : Evidence → Evidence → Evidence
  | .unlisted, _ | _, .unlisted => .unlisted
  | .absent, .absent => .absent
  | .absent, .required vs | .required vs, .absent
  | .absent, .optional vs | .optional vs, .absent => .optional vs
  | .required xs, .required ys => .required (xs ++ ys)
  | .optional xs, .required ys | .required xs, .optional ys
  | .optional xs, .optional ys => .optional (xs ++ ys)

theorem union (a b z) :
    admits (join a b) z ↔ admits a z ∨ admits b z := by
  cases a <;> cases b <;> cases z <;> simp [join, admits] <;> grind

def after (start : Evidence) : List Effect → Evidence
  | [] => start
  | .away :: xs => after start xs
  | .unknown :: _ => .unlisted
  | .replace v :: _ => known v

theorem branches (initial left right suffix z) :
    admits (after (join (summary initial left) (summary initial right)) suffix) z ↔
    Reaches initial (suffix ++ left) z ∨ Reaches initial (suffix ++ right) z := by
  simp only [← correspondence]
  induction suffix with
  | nil => exact union _ _ _
  | cons e es ih =>
    cases e <;> simp [after, summary, ih]

theorem mergedPaths (base : List Cell) (ne : base ≠ []) (initial left right suffix out)
    (ok : bound base (after (join (summary initial left) (summary initial right)) suffix) = some out)
    (z : Cell) :
    z ∈ out ↔ ∃ b ∈ base, ∃ p, (Reaches initial (suffix ++ left) p ∨
      Reaches initial (suffix ++ right) p) ∧ choose b p = z := by
  rw [precise base ne _ out ok]
  simp only [branches]

#print axioms mergedPaths
end Sigfactory.RecordBranches
