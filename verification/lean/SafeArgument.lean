import ArgumentPrefix
namespace Sigfactory.SafeArgument
open WriteOrder ArgumentPrefix ControllerRenders

-- The continuation for nil is outside the skipped send. For example,
-- an enclosing assignment must still store nil or fail on a frozen row.
def guarded (r : Result) (receiver : Value) (send : List Action) (onNil : Action) :=
  if receiver = .nil_ then thenDo r onNil else execute r send

theorem skipped (r : Result) (receiver : Value) (onNil : Action) :
    (∀ a b, guarded r receiver a onNil = guarded r receiver b onNil) ↔
      receiver = .nil_ ∨ r.exit ≠ .normal := by
  by_cases h : receiver = .nil_
  · simp [guarded, h]
  · simpa [guarded, h, execute] using ArgumentPrefix.exact r []

theorem diff (r : Result) (receiver : Value) (send : List Action) (onNil : Action) :
    guarded r receiver send onNil ≠ execute r send ↔
      receiver = .nil_ ∧ r.exit = .normal ∧ thenDo r onNil ≠ execute r send := by
  by_cases h : r.exit = .normal
  · by_cases n : receiver = .nil_ <;> simp [guarded, n, h]
  · simp [guarded, stopped r h, firstFailure r onNil h, h]

def storeNil (write : Nat → Nat) : Action := fun f s =>
  assign (FallbackEffects.direct .nil_ s) f (fun _ => write)

theorem nilWrite (r : Result) (normal : r.exit = .normal) (send write) :
    guarded r .nil_ send (storeNil write) =
      if r.frozen then {r with exit := .frozenWrite}
      else {r with state := write r.state} := by
  cases r with
  | mk e f s events =>
    simp at normal
    cases f <;> simp [guarded, thenDo, normal, storeNil, assign, FallbackEffects.direct]

#print axioms skipped
#print axioms diff
#print axioms nilWrite
end Sigfactory.SafeArgument
