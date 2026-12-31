namespace Skipped

variable {V : Type}

-- The result of the assignment and the local visible after it.
def run (take : Bool) (slot prior rhs : V) : V × V :=
  if take then (rhs, rhs) else (slot, prior)

theorem inside (slot prior rhs : V) : run true slot prior rhs = (rhs, rhs) := rfl

-- Exact join when both outcomes of the guard are possible.
theorem outside (slot prior rhs : V) (P : V → Prop) :
    (∀ take, P (run take slot prior rhs).2) ↔ P prior ∧ P rhs := by
  constructor
  · intro h
    exact ⟨h false, h true⟩
  · rintro ⟨hp, hr⟩ take
    cases take
    · exact hp
    · exact hr

-- A second invocation starts with a fresh local, but retains the slot.
theorem repeat_call (guard : V → Bool) (slot fresh rhs : V)
    (first : guard slot = true) (cached : guard rhs = false) :
    let initial := run (guard slot) slot fresh rhs
    let later := run (guard initial.1) initial.1 fresh rhs
    initial.2 = rhs ∧ later.1 = rhs ∧ later.2 = fresh := by
  simp [run, first, cached]

end Skipped
