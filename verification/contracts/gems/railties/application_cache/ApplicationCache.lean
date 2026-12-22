namespace Sigfactory.ApplicationCache

/-- Decode three observations, without claiming they establish app invariants. -/
def agrees (store replacement absent : Bool) := store && replacement && absent

theorem agrees_sound (r p n : Bool) (h : agrees r p n = true) :
    r = true ∧ p = true ∧ n = true := by
  simp only [agrees, Bool.and_eq_true] at h
  exact ⟨h.1.1, h.1.2, h.2⟩

end Sigfactory.ApplicationCache
