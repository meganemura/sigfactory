namespace Chain.QuerySetter

-- With two independent alternatives at every site, any omitted site can flip.
theorem necessary {I : Type} (review : I → Prop)
    (unique : ∀ a b : I → Bool, (∀ i, review i → a i = b i) → a = b) :
    ∀ i, review i := by
  classical
  intro i
  apply Classical.byContradiction
  intro missing
  have h := unique (fun _ => false) (fun j => if j = i then true else false) (by
    intro j seen
    have ne : j ≠ i := fun e => missing (e ▸ seen)
    simp [ne])
  have bad := congrFun h i
  simp at bad

theorem sufficient {I : Type} (review : I → Prop) (all : ∀ i, review i)
    (a b : I → Bool) (agree : ∀ i, review i → a i = b i) : a = b :=
  funext fun i => agree i (all i)

#print axioms necessary
#print axioms sufficient
end Chain.QuerySetter
