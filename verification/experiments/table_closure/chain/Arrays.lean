namespace Chain.Arrays

variable {A B : Type}

def Fits (ok : A → Prop) : Option A → Prop
  | none => True
  | some x => ok x

theorem lookup (ok : A → Prop) (xs : List A) (all : ∀ x ∈ xs, ok x)
    (i : Nat) : Fits ok xs[i]? := by
  by_cases h : i < xs.length
  · rw [List.getElem?_eq_getElem h]
    exact all _ (List.getElem_mem h)
  · rw [List.getElem?_eq_none (Nat.le_of_not_gt h)]
    trivial

theorem mapped (ok : A → Prop) (out : B → Prop) (f : A → B)
    (step : ∀ x, ok x → out (f x)) (xs : List A) (all : ∀ x ∈ xs, ok x)
    (i : Nat) : Fits out (xs.map f)[i]? := by
  apply lookup
  intro y hy
  obtain ⟨x, hx, rfl⟩ := List.mem_map.mp hy
  exact step x (all x hx)

theorem missing (xs : List A) : xs[xs.length]? = none := by simp

theorem empty (i : Nat) : ([] : List A)[i]? = none := by simp

-- Existential intermediate values. The output proof is independent
-- of any common tag on elements of the intermediate list.
theorem consume {Value State : Type} (produce : State → State → Value → Prop)
    (consumeValue : Value → State → State → Value → Prop)
    (shape ok : Value → Prop)
    (producer : ∀ s u v, produce s u v → shape v)
    (consumer : ∀ x u w v, shape x → consumeValue x u w v → ok v)
    {s w v} (run : ∃ u x, produce s u x ∧ consumeValue x u w v) : ok v := by
  obtain ⟨u, x, first, second⟩ := run
  exact consumer x u w v (producer s u x first) second

#print axioms consume
#print axioms lookup
#print axioms mapped
#print axioms missing
#print axioms empty
end Chain.Arrays
