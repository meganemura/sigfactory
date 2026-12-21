namespace Sigfactory.YieldSource

variable {α : Type}

-- A finite prefix of Array#each or Array#map, with a fresh read of
-- the receiver after each block. A snapshot records the state at entry.
def scan (i : Nat) : List (List α) → List α
  | [] => []
  | xs :: rest =>
    match xs[i]? with
    | none => []
    | some x => x :: scan (i+1) rest

def tap (x : α) := [x]

-- The local environment is read at the actual yield site.
structure Site (α : Type) where
  incoming : α
  bindingAtYield : Nat → α

def forward (slot : Nat) (sites : List (Site α)) :=
  sites.map (fun s => s.bindingAtYield slot)

theorem scan_safe (P : α → Prop) (i : Nat) (snapshots : List (List α))
    (inv : ∀ xs ∈ snapshots, ∀ x ∈ xs, P x) :
    ∀ x ∈ scan i snapshots, P x := by
  induction snapshots generalizing i with
  | nil => simp [scan]
  | cons xs rest ih =>
    simp only [scan]
    cases h : xs[i]? with
    | none => simp
    | some x =>
      simp only [List.forall_mem_cons]
      exact ⟨inv xs (by simp) x (List.mem_of_getElem? h),
        ih _ (fun ys mem => inv ys (by simp [mem]))⟩

theorem tap_safe (P : α → Prop) (x : α) (known : P x) :
    ∀ v ∈ tap x, P v := by simpa [tap]

theorem forwarded (slot : Nat) (sites : List (Site α))
    (stable : ∀ s ∈ sites, s.bindingAtYield slot = s.incoming) :
    forward slot sites = sites.map Site.incoming :=
  List.map_congr_left stable

-- Sites may be skipped or repeated. No return or liveness guarantee.
theorem wrapper_safe (P : α → Prop) (values : List α) (slot : Nat) (sites : List (Site α))
    (typed : ∀ x ∈ values, P x)
    (origin : ∀ s ∈ sites, s.incoming ∈ values)
    (stable : ∀ s ∈ sites, s.bindingAtYield slot = s.incoming) :
    ∀ x ∈ forward slot sites, P x := by
  rw [forwarded _ _ stable]
  intro x mem
  obtain ⟨s, hs, rfl⟩ := List.mem_map.mp mem
  exact typed _ (origin s hs)

#print axioms scan_safe

theorem array_wrapper (P : α → Prop) (snapshots : List (List α))
    (inv : ∀ xs ∈ snapshots, ∀ x ∈ xs, P x)
    (slot : Nat) (sites : List (Site α))
    (origin : ∀ s ∈ sites, s.incoming ∈ scan 0 snapshots)
    (stable : ∀ s ∈ sites, s.bindingAtYield slot = s.incoming) :
    ∀ x ∈ forward slot sites, P x :=
  wrapper_safe P _ slot sites (scan_safe P 0 snapshots inv) origin stable

-- 0 is a String tag, 1 is an Integer tag inserted via an alias.
example : 1 ∈ scan 0 ([[0], [0, 1], [0, 1]] : List (List Nat)) := by decide

#print axioms array_wrapper
#print axioms tap_safe
#print axioms wrapper_safe
end Sigfactory.YieldSource
