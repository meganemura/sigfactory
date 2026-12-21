import ControllerRenders
namespace Sigfactory.EnsureSend
open ControllerRenders

-- A normal cleanup discards its own value. An error replaces the pending exit.
def run {S E A : Type} (safe : Bool) (receiver : Value) (s : S)
    (pending : Sum E A) (dispatch : Value → S → S × Sum E Value) : S × Sum E A :=
  if safe && receiver == .nil_ then (s, pending)
  else
    let out := dispatch receiver s
    (out.1, match out.2 with
      | .inl e => .inl e
      | .inr _ => pending)

theorem edit {S E A : Type} (r : Value) (s : S) (p : Sum E A)
    (d : Value → S → S × Sum E Value) :
    run false r s p d ≠ run true r s p d ↔
      r = .nil_ ∧ ((d r s).1 ≠ s ∨ ∃ e, (d r s).2 = .inl e ∧ p ≠ .inl e) := by
  cases r <;> simp [run]
  cases h : d .nil_ s with
  | mk t result =>
    cases result <;> by_cases eq : t = s <;> simp [eq, ne_comm]

theorem pending {S E A : Type} (safe : Bool) (r : Value) (s : S) (p q : Sum E A)
    (d : Value → S → S × Sum E Value) :
    run safe r s p d ≠ run safe r s q d ↔
      p ≠ q ∧ ((safe = true ∧ r = .nil_) ∨ ∃ v, (d r s).2 = .inr v) := by
  by_cases h : safe = true ∧ r = .nil_
  · simp [run, h.1, h.2]
  · cases k : (d r s).2 <;> simp [run, h, k]

#print axioms edit
#print axioms pending
end Sigfactory.EnsureSend
