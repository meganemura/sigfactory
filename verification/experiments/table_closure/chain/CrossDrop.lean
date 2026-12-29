namespace Chain.CrossDrop
variable {C N R : Type}

def Stable (use : R → N → Prop) (has : C → N → Prop) (x : C) :=
  ∀ r n y, (∀ i j, use i j → i ≠ r → j ≠ n → has y j) → y = x

theorem criterion (use : R → N → Prop) (has : C → N → Prop) (x : C) :
    Stable use has x ↔
    ∀ r n y, y ≠ x → ∃ i j, use i j ∧ i ≠ r ∧ j ≠ n ∧ ¬ has y j := by
  constructor
  · intro stable r n y different
    apply Classical.byContradiction
    intro absent
    apply different
    apply stable r n
    intro i j call ir jn
    exact Classical.byContradiction fun bad => absent ⟨i, j, call, ir, jn, bad⟩
  · intro witness r n y accepts
    apply Classical.byContradiction
    intro different
    obtain ⟨i, j, call, ir, jn, bad⟩ := witness r n y different
    exact bad (accepts i j call ir jn)

#print axioms criterion
end Chain.CrossDrop
