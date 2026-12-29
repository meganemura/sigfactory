namespace Chain.Resilience
variable {C N : Type}

def isolates (has : C → N → Prop) (names : N → Prop) (x : C) :=
  ∀ y, (∀ n, names n → has y n) → y = x

theorem survives (has : C → N → Prop) (a b : N → Prop) (x : C)
    (left : isolates has a x) (right : isolates has b x)
    (separate : ∀ n, a n → ¬ b n) (removed : N) :
    isolates has (fun n => (a n ∨ b n) ∧ n ≠ removed) x := by
  intro y hy
  by_cases h : a removed
  · apply right
    intro n hn
    exact hy n ⟨.inr hn, fun e => separate removed h (e ▸ hn)⟩
  · apply left
    intro n hn
    exact hy n ⟨.inl hn, fun e => h (e ▸ hn)⟩

#print axioms survives
end Chain.Resilience
