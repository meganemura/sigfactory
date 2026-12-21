import EnsureSend
namespace Sigfactory.EnsureContext
open ControllerRenders

variable {S E A : Type}

def current (outer : Option E) (p : Sum E A) : Option E :=
  match p with
  | .inl e => some e
  | .inr _ => outer

def run (safe : Bool) (r : Value) (s : S) (outer : Option E) (p : Sum E A)
    (d : Option E → Value → S → S × Sum E Value) :=
  EnsureSend.run safe r s p (d (current outer p))

-- The normal cleanup value is discarded, so only retain state and error.
def effect (out : S × Sum E Value) : S × Option E :=
  (out.1, match out.2 with | .inl e => some e | .inr _ => none)

theorem reuse (safe : Bool) (r : Value) (s : S) (a b : Option E) (p q : Sum E A)
    (d : Option E → Value → S → S × Sum E Value)
    (h : effect (d (current a p) r s) = effect (d (current b q) r s)) :
    run safe r s a p d ≠ run safe r s b q d ↔
      p ≠ q ∧ ((safe = true ∧ r = .nil_) ∨ ∃ v, (d (current a p) r s).2 = .inr v) := by
  have eq : run safe r s b q d = EnsureSend.run safe r s q (d (current a p)) := by
    unfold run EnsureSend.run
    split
    · rfl
    · cases h1 : d (current a p) r s with
      | mk t x =>
        cases h2 : d (current b q) r s with
        | mk u y =>
          cases x <;> cases y <;> simp_all [effect]
  rw [eq]
  exact EnsureSend.pending safe r s p q _

theorem shadow (safe : Bool) (r : Value) (s : S) (a b : Option E) (e : E)
    (d : Option E → Value → S → S × Sum E Value) :
    run safe r s a (.inl e : Sum E A) d = run safe r s b (.inl e : Sum E A) d := rfl

#print axioms reuse
#print axioms shadow
end Sigfactory.EnsureContext
