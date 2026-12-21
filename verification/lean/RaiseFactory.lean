import DirectCause
namespace Sigfactory.RaiseFactory

structure Error where
  kind : Nat
  message : Nat
  deriving DecidableEq

-- A handler may hide the message. An uncaught exit exposes both fields.
def observe (handler : Nat → Option Nat) (reads : Nat → Bool) (e : Error) :
    Sum Error (Nat × Option Nat) :=
  match handler e.kind with
  | none => .inl e
  | some i => .inr (i, if reads i then some e.message else none)

theorem edit (handler : Nat → Option Nat) (reads : Nat → Bool) (k x y : Nat) :
    observe handler reads ⟨k,x⟩ ≠ observe handler reads ⟨k,y⟩ ↔
    x ≠ y ∧ (handler k = none ∨ ∃ i, handler k = some i ∧ reads i = true) := by
  cases h : handler k with
  | none => simp [observe, h]
  | some i => cases r : reads i <;> simp [observe, h, r]

-- E.new(m).exception versus E.exception(m), assuming successful hooks.
theorem rewrite (handler : Nat → Option Nat) (reads : Nat → Bool)
    (make classHook : Nat → Error) (instanceHook : Error → Error) (m : Nat)
    (classOk : classHook m = make m) (instanceOk : instanceHook (make m) = make m) :
    observe handler reads (instanceHook (make m)) = observe handler reads (classHook m) := by
  rw [classOk, instanceOk]

#print axioms edit
#print axioms rewrite
end Sigfactory.RaiseFactory
