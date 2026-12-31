import Std

namespace HashSlot

variable {V : Type}

-- None denotes an absent key. A present Ruby nil is some nilValue.
structure Result (V : Type) where
  value : V
  stored : Option V
  wrote : Bool

def assign (truth : V → Bool) (slot : Option V) (fallback rhs : V) : Result V :=
  let old := slot.getD fallback
  if truth old then ⟨old, slot, false⟩ else ⟨rhs, some rhs, true⟩

theorem missing (truth : V → Bool) (slot : Option V) (fallback rhs : V) :
    (assign truth slot fallback rhs).stored = none ↔
      slot = none ∧ truth fallback = true := by
  cases slot <;> simp [assign] <;> split <;> simp_all

theorem linked (truth : V → Bool) (slot : Option V) (fallback rhs : V)
    (valid : slot ≠ none ∨ truth fallback = false) :
    (assign truth slot fallback rhs).stored =
      some (assign truth slot fallback rhs).value := by
  cases slot <;> simp_all [assign] <;> split <;> simp

-- A falsey old entry need not have the desired type.
theorem typed (truth : V → Bool) (slot : Option V) (fallback rhs : V)
    (p : V → Prop) (prior : ∀ v, slot = some v → truth v = true → p v)
    (defaultOk : slot = none → truth fallback = true → p fallback)
    (newOk : p rhs) : p (assign truth slot fallback rhs).value := by
  cases slot with
  | none =>
    simp only [assign, Option.getD_none]
    split
    · exact defaultOk rfl (by assumption)
    · exact newOk
  | some v =>
    simp only [assign, Option.getD_some]
    split
    · exact prior v rfl (by assumption)
    · exact newOk

example : (assign id none true false).stored = none ∧
    (assign id none true false).value = true := by decide

end HashSlot
