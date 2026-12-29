namespace Chain.WriterRoutes
variable {Owner Name : Type}

def Fits (has : Owner → Name → Prop) (uses : List Name) (o : Owner) :=
  ∀ n ∈ uses, has o n

theorem shared (has : Owner → Name → Prop) (field param : Owner)
    (calls writes : List Name) (same : field = param)
    (left : Fits has calls field) (right : Fits has writes param)
    (chosen : Owner) (unique : ∀ o, Fits has (calls ++ writes) o → o = chosen) :
    field = chosen ∧ param = chosen := by
  subst param
  have h : field = chosen := by
    apply unique
    intro n hn
    cases List.mem_append.mp hn with
    | inl h => exact left n h
    | inr h => exact right n h
  exact ⟨h, h⟩

theorem outside (has : Owner → Name → Prop) (uses : List Name)
    (x y : Owner) (hx : Fits has uses x) (hy : Fits has uses y) (diff : x ≠ y) :
    ¬ ∃ z, ∀ o, Fits has uses o → o = z := by
  rintro ⟨z, only⟩
  exact diff ((only x hx).trans (only y hy).symm)

#print axioms shared
#print axioms outside
end Chain.WriterRoutes
