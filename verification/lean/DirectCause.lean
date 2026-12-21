import DelegateError
namespace Sigfactory.DirectCause
open DelegateError ControllerRenders

-- Existing direct cause of a distinct, unfrozen replacement.
-- none = omitted, some none = explicit nil.
def attach (caught : Nat) (old : Option Nat) : Option (Option Nat) → Option Nat
  | none => old.orElse (fun _ => some caught)
  | some none => old
  | some (some other) => some other

def observe (caught target : Nat) (old : Option Nat)
    (probe : Sum Nat Bool) (reply : Sum Nat Value) (option : Option (Option Nat)) :=
  let result := (run caught probe reply).2
  (result, if result = .inl target then attach caught old option else old)

theorem suppress (caught target : Nat) (old : Option Nat)
    (probe : Sum Nat Bool) (reply : Sum Nat Value) (distinct : target ≠ caught) :
    observe caught target old probe reply none ≠
      observe caught target old probe reply (some none) ↔
    old = none ∧ (probe = .inl target ∨ (probe = .inr true ∧ reply = .inl target)) := by
  rw [← replaced caught target probe reply distinct]
  unfold observe
  cases old <;> by_cases h : (run caught probe reply).2 = .inl target <;>
    simp [h, attach]

#print axioms suppress
end Sigfactory.DirectCause
