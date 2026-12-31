namespace ConditionalCycles

variable {V : Type} (enabled : V → Bool)

def forward (s : V × V) : V × V :=
  if enabled s.1 then (s.2, s.2) else s

def back (s : V × V) : V × V := (s.1, s.1)

inductive Reach (start : V × V) : V × V → Prop where
  | init : Reach start start
  | next {s} : Reach start s → Reach start (forward enabled s)
  | prev {s} : Reach start s → Reach start (back s)

@[simp] theorem diagonal (x : V) : forward enabled (x, x) = (x, x) := by
  simp [forward]

theorem exact_states (a b : V) (s : V × V) :
    Reach enabled (a, b) s ↔
      s = (a, b) ∨ s = (a, a) ∨ (enabled a = true ∧ s = (b, b)) := by
  constructor
  · intro h
    induction h with
    | init => exact Or.inl rfl
    | next _ ih =>
      rcases ih with rfl | rfl | ⟨e, rfl⟩
      · cases he : enabled a <;> simp [forward, he]
      · simp
      · simp [e]
    | prev _ ih =>
      rcases ih with rfl | rfl | ⟨e, rfl⟩ <;> simp [back, *]
  · rintro (rfl | rfl | ⟨e, rfl⟩)
    · exact .init
    · exact .prev .init
    · simpa [forward, e] using (Reach.next (enabled := enabled) (Reach.init (start := (a, b))))

-- Both assignments return the value of the destination after the call.
theorem exact_returns (a b x : V) (call : V × V → V)
    (fixed : ∀ v, call (v, v) = v)
    (first : call (a, b) = a ∨ (enabled a = true ∧ call (a, b) = b)) :
    (∃ s, Reach enabled (a, b) s ∧ call s = x) ↔
      x = a ∨ (enabled a = true ∧ x = b) := by
  constructor
  · rintro ⟨s, h, rfl⟩
    rcases (exact_states enabled a b s).mp h with rfl | rfl | ⟨e, rfl⟩
    · exact first
    · exact Or.inl (fixed a)
    · exact Or.inr ⟨e, fixed b⟩
  · rintro (hx | ⟨e, hx⟩) <;> subst x
    · exact ⟨(a, a), .prev .init, fixed a⟩
    · exact ⟨(b, b), (exact_states enabled a b _).mpr (.inr (.inr ⟨e, rfl⟩)), fixed b⟩

theorem forward_returns (a b x : V) :
    (∃ s, Reach enabled (a, b) s ∧ (forward enabled s).1 = x) ↔
      x = a ∨ (enabled a = true ∧ x = b) := by
  apply exact_returns enabled a b x (fun s => (forward enabled s).1)
  · intro v
    simp
  · cases e : enabled a <;> simp [forward, e]

theorem back_returns (a b x : V) :
    (∃ s, Reach enabled (a, b) s ∧ (back s).2 = x) ↔
      x = a ∨ (enabled a = true ∧ x = b) :=
  exact_returns enabled a b x (fun s => (back s).2) (fun _ => rfl) (.inl rfl)

end ConditionalCycles
