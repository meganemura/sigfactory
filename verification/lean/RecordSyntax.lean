import RecordSchema

namespace Sigfactory.RecordSyntax
open RecordRead RecordMerge RecordSchema

-- Normalized single-receiver symbol reads after lexical validation.
inductive Expr where
  | null
  | symbol (id : Nat)
  | index (key : Nat)
  | fallback (key : Nat) (body : Expr)

def eval (h : Nat → Cell) : Expr → Nat
  | .null => 0
  | .symbol id => id + 1
  | .index k => (h k).getD 0
  | .fallback k body => match h k with
    | none => eval h body
    | some v => v

def lower : Expr → Source
  | .null => .literal 0
  | .symbol id => .literal (id + 1)
  | .index k => .lookup k
  | .fallback k body => .fetch k (lower body)

theorem value (e : Expr) : valid (lower e) := by
  induction e with
  | fallback _ _ ih => exact ih
  | _ => trivial

theorem preserves (h e) : patch h (lower e) = some (eval h e) := by
  induction e with
  | fallback k body ih => cases eq : h k <;> simp [patch, lower, eval, eq, ih]
  | _ => rfl

theorem guarded (f h e) :
    accepts f h (lower e) = true ↔
      f .merge = some 1 ∧ run f h (lower e) = some (some (eval h e)) := by
  rw [checked, preserves]

#print axioms guarded
end Sigfactory.RecordSyntax
