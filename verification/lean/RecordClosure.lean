namespace Sigfactory.RecordClosure

abbrev Rule := Nat × List Nat

inductive Proven (g : List Rule) : Nat → Prop where
  | intro (r : Rule) (seen : r ∈ g) (deps : ∀ d ∈ r.2, Proven g d) : Proven g r.1

def scan : List Rule → List Nat → List Nat
  | [], s => s
  | r :: rs, s =>
    scan rs (if r.1 ∉ s ∧ r.2.all s.contains then r.1 :: s else s)

def Valid (g : List Rule) (s : List Nat) :=
  s.Nodup ∧ ∀ n ∈ s, Proven g n

theorem pass (g rs s) (sub : rs ⊆ g) (ok : Valid g s) :
    s.Sublist (scan rs s) ∧ Valid g (scan rs s) ∧
    ∀ r ∈ rs, r.2 ⊆ s → r.1 ∈ scan rs s := by
  induction rs generalizing s with
  | nil => simp [scan, ok]
  | cons r rs ih =>
    let t := if r.1 ∉ s ∧ r.2.all s.contains then r.1 :: s else s
    have step : s.Sublist t ∧ Valid g t ∧ (r.2 ⊆ s → r.1 ∈ t) := by
      unfold t
      split
      · rename_i h
        refine ⟨List.sublist_cons_self _ _, ⟨List.nodup_cons.mpr ⟨h.1, ok.1⟩, ?_⟩, by simp⟩
        intro n hn
        rcases List.mem_cons.mp hn with eq | mem
        · subst n
          exact .intro r (sub (by simp)) (fun d hd => ok.2 d (by simpa using List.all_eq_true.mp h.2 d hd))
        · exact ok.2 n mem
      · rename_i h
        refine ⟨List.Sublist.refl _, ok, ?_⟩
        intro deps
        by_cases hit : r.1 ∈ s
        · exact hit
        · exact False.elim (h ⟨hit, List.all_eq_true.mpr (fun d hd => by simpa using deps hd)⟩)
    obtain ⟨grow, valid, ready⟩ := ih t (fun _ h => sub (List.mem_cons_of_mem _ h)) step.2.1
    refine ⟨step.1.trans grow, valid, ?_⟩
    intro a ha deps
    rcases List.mem_cons.mp ha with eq | mem
    · subst a
      exact grow.subset (step.2.2 deps)
    · exact ready a mem (List.Subset.trans deps step.1.subset)

def loop (g : List Rule) : Nat → List Nat → List Nat
  | 0, s => s
  | fuel+1, s =>
    let t := scan g s
    if s.length = t.length then s else loop g fuel t

theorem converges (g fuel s) (ok : Valid g s) (budget : g.length < s.length + fuel) :
    ∀ n, n ∈ loop g fuel s ↔ Proven g n := by
  induction fuel generalizing s with
  | zero =>
    have bound : s.length ≤ (g.map Prod.fst).length := ok.1.length_le_of_subset (by
      intro n hn
      cases ok.2 n hn with
      | intro r seen _ => exact List.mem_map_of_mem seen)
    simp at bound
    omega
  | succ fuel ih =>
    obtain ⟨grow, valid, ready⟩ := pass g g s (by exact fun _ h => h) ok
    simp only [loop]
    split
    · rename_i eq
      rw [← grow.eq_of_length eq] at ready
      intro n
      refine ⟨ok.2 n, ?_⟩
      intro p
      induction p with
      | intro r seen _ deps => exact ready r seen (fun {_} h => deps _ h)
    · exact ih _ valid (by have := grow.length_le; omega)

def solve (g : List Rule) := loop g (g.length + 1) []

theorem least (g n) : n ∈ solve g ↔ Proven g n :=
  converges g _ [] (by simp [Valid]) (by simp) n

theorem monotone {g h : List Rule} (sub : g ⊆ h) {n} (p : Proven g n) : Proven h n := by
  induction p with
  | intro r seen _ deps => exact .intro r (sub seen) deps

theorem order {g h : List Rule} (perm : g.Perm h) (n) :
    n ∈ solve g ↔ n ∈ solve h := by
  rw [least, least]
  exact ⟨monotone perm.subset, monotone perm.symm.subset⟩

-- Includes cycles, missing nodes and callers blocked by them.
theorem blocked (g : List Rule) (bad : List Nat)
    (trap : ∀ r ∈ g, r.1 ∈ bad → ∃ d ∈ r.2, d ∈ bad) (n) (hit : n ∈ bad) :
    n ∉ solve g := by
  rw [least]
  intro p
  induction p with
  | intro r seen _ ih =>
    obtain ⟨d, hd, stuck⟩ := trap r seen hit
    exact ih d hd stuck

-- The application-specific obligation is local to each accepted rule.
theorem transfer (g : List Rule) (safe : Nat → Prop)
    (step : ∀ r ∈ g, (∀ d ∈ r.2, safe d) → safe r.1) :
    ∀ n ∈ solve g, safe n := by
  intro n hit
  have p := (least g n).mp hit
  clear hit
  induction p with
  | intro r seen _ deps => exact step r seen deps

#print axioms order
#print axioms blocked
#print axioms transfer
end Sigfactory.RecordClosure
