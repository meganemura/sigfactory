namespace Sigfactory.CurrentCopy

-- Store, key and referenced object IDs. The object's contents are separate.
abbrev Heap := Nat → Nat → Option Nat
structure Write where
  store : Nat
  key : Nat
  value : Option Nat

def applyWrite (h : Heap) (w : Write) : Heap :=
  fun s k => if w.store = s ∧ w.key = k then w.value else h s k

def clearOf (xs : List Write) (s k : Nat) :=
  xs.all fun w => !(w.store == s && w.key == k)

theorem frame (xs s k) (h : Heap) (ok : clearOf xs s k = true) :
    xs.foldl applyWrite h s k = h s k := by
  induction xs generalizing h with
  | nil => rfl
  | cons w xs ih =>
    simp [clearOf] at ok
    rw [List.foldl_cons, ih (applyWrite h w) (by simpa [clearOf] using ok.2)]
    rcases ok.1 with ne | ne <;> simp [applyWrite, ne]

theorem copyOnly (xs : List Write) (live copy k : Nat) (h : Heap)
    (fresh : copy ≠ live) (onlyCopy : ∀ w ∈ xs, w.store = copy) :
    xs.foldl applyWrite h live k = h live k := by
  apply frame
  simp only [clearOf, List.all_eq_true]
  intro w mem
  simp [onlyCopy w mem, fresh]

example : [Write.mk 1 2 none].foldl applyWrite (fun _ _ => some 3) 1 2 = none := rfl
#print axioms frame
#print axioms copyOnly
end Sigfactory.CurrentCopy
