namespace ForwardedArity

def binds (required optional : Nat) (rest : Bool) (count : Nat) : Prop :=
  required ≤ count ∧ (rest = true ∨ count ≤ required + optional)

def possible (required optional : Nat) (rest : Bool) (fixed : Nat) (spread : Bool) : Bool :=
  (spread || decide (required ≤ fixed)) && (rest || decide (fixed ≤ required + optional))

theorem exact_overlap (r o : Nat) (rest : Bool) (f : Nat) (spread : Bool) :
    possible r o rest f spread = true ↔
      ∃ extra : Nat, (spread = true ∨ extra = 0) ∧ binds r o rest (f + extra) := by
  simp only [possible, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq, binds]
  constructor
  · intro h
    refine ⟨r - f, ?_⟩
    cases spread <;> cases rest <;> simp_all <;> omega
  · rintro ⟨extra, h⟩
    cases spread <;> cases rest <;> simp_all <;> omega

theorem least_extra (r o f extra : Nat) (rest : Bool)
    (h : binds r o rest (f + extra)) : r - f ≤ extra := by
  have := h.1
  omega

end ForwardedArity
