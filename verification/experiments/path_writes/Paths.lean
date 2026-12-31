namespace PathWrites

abbrev Cell := Nat × String
abbrev Heap := Cell → Nat
abbrev Write := Cell × Nat

def read (h : Heap) (root : Nat) : List String → Nat
  | [] => root
  | k :: ks => read h (h (root, k)) ks

def footprint (h : Heap) (root : Nat) : List String → List Cell
  | [] => []
  | k :: ks => (root, k) :: footprint h (h (root, k)) ks

def update (h : Heap) (w : Write) : Heap :=
  fun c => if c = w.1 then w.2 else h c

theorem agree {h g : Heap} (root : Nat) (ks : List String)
    (same : ∀ c ∈ footprint h root ks, g c = h c) :
    read g root ks = read h root ks := by
  induction ks generalizing root with
  | nil => rfl
  | cons k ks ih =>
    have first := same (root, k) (by simp [footprint])
    simp only [read, first]
    exact ih _ fun c hc => same c (List.mem_cons_of_mem _ hc)

theorem untouched (h : Heap) (writes : List Write) (c : Cell)
    (free : ∀ w ∈ writes, c ≠ w.1) : writes.foldl update h c = h c := by
  induction writes generalizing h with
  | nil => rfl
  | cons w ws ih =>
    rw [List.foldl_cons, ih (update h w) (fun v hv => free v (List.mem_cons_of_mem _ hv))]
    simp [update, free w (by simp)]

/-- The cells may be overapproximated. Check the original path only. -/
theorem stable (h : Heap) (root : Nat) (ks : List String) (writes : List Write)
    (reads changes : Cell → Prop)
    (cover : ∀ c ∈ footprint h root ks, reads c)
    (effects : ∀ w ∈ writes, changes w.1)
    (apart : ∀ c, reads c → ¬ changes c) :
    read (writes.foldl update h) root ks = read h root ks := by
  apply agree
  intro c hc
  apply untouched
  intro w hw eq
  exact apart c (cover c hc) (eq.symm ▸ effects w hw)

#print axioms stable
end PathWrites
