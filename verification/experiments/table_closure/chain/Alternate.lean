namespace Chain.Alternate
variable {V : Type}

theorem join (primary callback : V → Prop) (ok : V → Prop)
    (known : ∀ v, primary v → ok v) :
    (∀ v, primary v ∨ callback v → ok v) ↔ (∀ v, callback v → ok v) := by
  constructor
  · exact fun h v hv => h v (.inr hv)
  · exact fun h v hv => hv.elim (known v) (h v)

theorem captured (ok : V → Prop) {input read passed : V}
    (arg : ok input) (unchanged : read = input) (identity : passed = read) :
    ok passed := by rw [identity, unchanged]; exact arg

#print axioms join
#print axioms captured
end Chain.Alternate
