namespace Chain.GemInputs
variable {K V : Type}

theorem rest (ok : V → Prop) (args : List V) (all : ∀ v ∈ args, ok v)
    {v : V} (source : v ∈ args) : ok v := all v source

theorem packed (ok : K → V → Prop) (pairs : List (K × V))
    (all : ∀ p ∈ pairs, ok p.1 p.2) {k : K} {v : V}
    (source : (k, v) ∈ pairs) : ok k v := all (k, v) source

theorem shapeOnly : ∃ xs : List Bool, xs.length = 1 ∧ false ∈ xs :=
  ⟨[false], rfl, by simp⟩

#print axioms rest
#print axioms packed
#print axioms shapeOnly
end Chain.GemInputs
