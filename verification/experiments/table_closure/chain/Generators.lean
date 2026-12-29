namespace Chain.Generators
variable {V O : Type}

def split (convert : V → Option O) (init : List V) (last : V) :
    List V × Option O :=
  match convert last with
  | none => (init ++ [last], none)
  | some o => (init, some o)

theorem earlier (convert : V → Option O) (init : List V) (last x : V)
    (h : x ∈ init) : x ∈ (split convert init last).1 := by
  unfold split
  split <;> simp [h]

theorem lastRole (convert : V → Option O) (init : List V) (last : V) :
    (split convert init last).1 = init ++ [last] ↔ convert last = none := by
  cases h : convert last with
  | none => simp [split, h]
  | some o =>
    simp only [split, h, reduceCtorEq, iff_false]
    intro e
    have impossible := congrArg List.length e
    simp at impossible

#print axioms earlier
#print axioms lastRole
end Chain.Generators
