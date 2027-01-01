namespace GuardFlow

/-- For and, continue on true. For or, continue on false. -/
inductive Tree (A : Type) where
  | atom (a : A)
  | join (on : Bool) (left right : Tree A)

variable {A S F : Type}

def run (step : A → S → Bool × S) : Tree A → S → Bool × S
  | .atom a, s => step a s
  | .join on l r, s =>
    let (b, s') := run step l s
    if b = on then run step r s' else (b, s')

def paths (next : A → F → List (Bool × F)) : Tree A → F → List (Bool × F)
  | .atom a, f => next a f
  | .join on l r, f =>
    (paths next l f).flatMap fun (b, g) =>
      if b = on then paths next r g else [(b, g)]

theorem covers (step : A → S → Bool × S) (next : A → F → List (Bool × F))
    (holds : F → S → Prop)
    (atom : ∀ a f s, holds f s →
      ∃ g, ((step a s).1, g) ∈ next a f ∧ holds g (step a s).2)
    (t : Tree A) (f : F) (s : S) (start : holds f s) :
    ∃ g, ((run step t s).1, g) ∈ paths next t f ∧ holds g (run step t s).2 := by
  induction t generalizing f s with
  | atom a => exact atom a f s start
  | join on l r il ir =>
    obtain ⟨g, member, valid⟩ := il f s start
    cases eq : run step l s with
    | mk b u =>
      rw [eq] at member valid
      simp only [run, paths, eq]
      by_cases e : b = on
      · obtain ⟨h, right, post⟩ := ir g u valid
        simp only [ite_eq_left e]
        exact ⟨h, List.mem_flatMap.mpr ⟨(b, g), member, by simpa [e] using right⟩, post⟩
      · simp only [ite_eq_right e]
        exact ⟨g, List.mem_flatMap.mpr ⟨(b, g), member, by simp [e]⟩, valid⟩

theorem accepted (step : A → S → Bool × S) (next : A → F → List (Bool × F))
    (holds : F → S → Prop)
    (atom : ∀ a f s, holds f s →
      ∃ g, ((step a s).1, g) ∈ next a f ∧ holds g (step a s).2)
    (t : Tree A) (f : F) (s : S) (start : holds f s)
    (P : S → Prop)
    (check : ∀ g, (true, g) ∈ paths next t f → ∀ u, holds g u → P u)
    (taken : (run step t s).1 = true) : P (run step t s).2 := by
  obtain ⟨g, member, valid⟩ := covers step next holds atom t f s start
  rw [taken] at member
  exact check g member _ valid

#print axioms accepted
end GuardFlow
