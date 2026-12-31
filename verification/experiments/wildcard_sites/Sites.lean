namespace WildcardSites

variable {Site : Type}

-- A report at any site makes all selectors uncertain.
def active (sites : Site → Prop) : Prop := ∃ s, sites s

-- The two scans are fixed for the input. Retain previous reports.
open Classical in
noncomputable def scan (initial expanded sites : Site → Prop) : Site → Prop :=
  fun s => sites s ∨ (if active sites then expanded s else initial s)

variable (initial expanded sites : Site → Prop)

theorem decision :
    active (scan initial expanded sites) ↔ active sites ∨ active initial := by
  classical
  by_cases h : active sites
  · obtain ⟨s, hs⟩ := h
    exact iff_of_true ⟨s, Or.inl hs⟩ (Or.inl ⟨s, hs⟩)
  · unfold active
    simp only [scan, h, ite_false]
    exact exists_or

theorem stable_decision :
    active (scan initial expanded (scan initial expanded sites)) ↔
      active (scan initial expanded sites) := by
  rw [decision, decision]
  simp

theorem stable_sites :
    scan initial expanded (scan initial expanded (scan initial expanded sites)) =
      scan initial expanded (scan initial expanded sites) := by
  classical
  funext s
  have eq := propext (stable_decision initial expanded sites)
  unfold scan at eq ⊢
  rw [eq]
  simp [or_assoc]

-- The first report need not identify every site.
example :
    let first := scan (fun n : Nat => n = 2) (fun _ => True)
    ¬ first (fun _ => False) 1 ∧ first (first (fun _ => False)) 1 := by
  simp [scan, active]

end WildcardSites
