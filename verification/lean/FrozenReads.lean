namespace Sigfactory.FrozenReads

structure Cell where
  frozen : Bool
  fields : List Nat
  deriving DecidableEq

abbrev Heap := Nat → Cell

def sealedGraph (h : Heap) (ids : List Nat) (root : Nat) : Bool :=
  ids.contains root && ids.all (fun i =>
    (h i).frozen && (h i).fields.all (fun j => ids.contains j))

-- A blocked store leaves the heap unchanged. Exceptions are not modeled.
def store (h : Heap) (w : Nat × Cell) : Heap :=
  fun i => if i = w.1 && !(h i).frozen then w.2 else h i

theorem fixed (ws : List (Nat × Cell)) (h : Heap) (i : Nat)
    (f : (h i).frozen = true) : ws.foldl store h i = h i := by
  induction ws generalizing h with
  | nil => rfl
  | cons w rest ih =>
    have eq : store h w i = h i := by simp [store, f]
    rw [List.foldl_cons, ih _ (by rw [eq]; exact f), eq]

def read (h : Heap) (i : Nat) : List Nat → Option Cell
  | [] => some (h i)
  | k :: ks => (h i).fields[k]?.bind (fun j => read h j ks)

theorem stable (h : Heap) (ids : List Nat) (root : Nat) (path : List Nat)
    (ws : List (Nat × Cell)) (ok : sealedGraph h ids root = true) :
    read (ws.foldl store h) root path = read h root path := by
  obtain ⟨mem, all⟩ := Bool.and_eq_true_iff.mp ok
  clear ok
  induction path generalizing root with
  | nil =>
    have prop := List.all_eq_true.mp all root (List.contains_iff_mem.mp mem)
    simp [read, fixed ws h root (Bool.and_eq_true_iff.mp prop).1]
  | cons k ks ih =>
    have prop := Bool.and_eq_true_iff.mp
      (List.all_eq_true.mp all root (List.contains_iff_mem.mp mem))
    rw [read, read, fixed ws h root prop.1]
    cases e : (h root).fields[k]? with
    | none => rfl
    | some j =>
      have m := List.all_eq_true.mp prop.2 j (List.mem_of_getElem? e)
      exact ih j m

#print axioms stable
end Sigfactory.FrozenReads
