namespace Sigfactory.CallerRoots

-- A fact is a parameter slot paired with one atomic type alternative.
abbrev Fact := Nat × Nat
abbrev Edge := Nat × Nat

inductive Flow (roots : List Fact) (edges : List Edge) : Fact → Prop
  | seed {p} : p ∈ roots → Flow roots edges p
  | forward {a b t} : (a,b) ∈ edges → Flow roots edges (a,t) → Flow roots edges (b,t)

-- Rows arrive in derivation order, so a cycle cannot witness itself.
def grounded (roots : List Fact) (edges : List Edge) (seen : List Fact) : List Fact → Bool
  | [] => true
  | (b,t) :: rest =>
    (roots.contains (b,t) || edges.any (fun e => e.2 == b && seen.contains (e.1,t))) &&
    grounded roots edges ((b,t) :: seen) rest

def closed (roots : List Fact) (edges : List Edge) (facts : List Fact) : Bool :=
  roots.all (facts.contains ·) && edges.all fun e =>
    facts.all fun p => p.1 != e.1 || facts.contains (e.2,p.2)

def check (roots : List Fact) (edges : List Edge) (facts : List Fact)
    (unknown targets : List Nat) : Bool :=
  unknown.isEmpty && targets.all (fun b => facts.any (fun p => p.1 == b)) &&
  grounded roots edges [] facts && closed roots edges facts

theorem supported (roots : List Fact) (edges : List Edge) (seen facts : List Fact)
    (base : ∀ p ∈ seen, Flow roots edges p)
    (ok : grounded roots edges seen facts = true) :
    ∀ p ∈ facts, Flow roots edges p := by
  induction facts generalizing seen with
  | nil => simp
  | cons head rest ih =>
    obtain ⟨b,t⟩ := head
    simp only [grounded, Bool.and_eq_true, Bool.or_eq_true, List.contains_iff_mem,
      List.any_eq_true, beq_iff_eq] at ok
    have now : Flow roots edges (b,t) := by
      rcases ok.1 with root | ⟨e, edge, eq, prior⟩
      · exact .seed root
      · subst b
        exact .forward edge (base _ prior)
    have keep : ∀ p ∈ ((b,t) :: seen), Flow roots edges p := by
      simp only [List.forall_mem_cons]
      exact ⟨now, base⟩
    exact List.forall_mem_cons.mpr ⟨now, ih _ keep ok.2⟩

theorem exactFlow (roots edges facts unknown targets)
    (ok : check roots edges facts unknown targets = true) (p : Fact) :
    p ∈ facts ↔ Flow roots edges p := by
  simp only [check, closed, Bool.and_eq_true, List.all_eq_true, List.contains_iff_mem] at ok
  constructor
  · exact supported roots edges [] facts (by simp) ok.1.2 p
  · intro h
    induction h with
    | seed mem => exact ok.2.1 _ mem
    | forward edge _ ih =>
      have step := ok.2.2 _ edge _ ih
      simpa using step

theorem nonempty (roots edges facts unknown targets)
    (ok : check roots edges facts unknown targets = true) (b : Nat) (target : b ∈ targets) :
    ∃ t, Flow roots edges (b,t) := by
  have h := ok
  simp only [check, Bool.and_eq_true, List.all_eq_true, List.any_eq_true, beq_iff_eq] at h
  obtain ⟨⟨a,t⟩, mem, eq⟩ := h.1.1.2 b target
  change a = b at eq
  subst a
  exact ⟨t, (exactFlow _ _ _ _ _ ok _).mp mem⟩

#print axioms exactFlow
-- Adding edges cannot destroy existing derivations. Reuse requires
-- closure under the new edges, even when no new root was added.
theorem extend (roots edges facts unknown targets)
    (ok : check roots edges facts unknown targets = true) (added : List Edge) :
    check roots (edges ++ added) facts unknown targets = true ↔
      closed roots added facts = true := by
  have mono : ∀ rest seen, grounded roots edges seen rest = true →
      grounded roots (edges ++ added) seen rest = true := by
    intro rest
    induction rest with
    | nil => simp [grounded]
    | cons p rest ih =>
      obtain ⟨b,t⟩ := p
      intro seen h
      simp only [grounded, Bool.and_eq_true, List.any_append, Bool.or_eq_true] at h ⊢
      exact ⟨h.1.imp_right Or.inl, ih _ h.2⟩
  simp only [check, closed, Bool.and_eq_true, List.all_append] at ok ⊢
  exact ⟨fun h => ⟨ok.2.1, h.2.2.2⟩,
    fun h => ⟨⟨ok.1.1, mono _ _ ok.1.2⟩, ok.2.1, ok.2.2, h.2⟩⟩

#print axioms extend
#print axioms nonempty
end Sigfactory.CallerRoots
