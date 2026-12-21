import KeywordFootprint

namespace Sigfactory.KeywordCaptures
open KeywordFootprint

-- A use under n nested blocks crosses the analyzed block when its
-- lexical depth exceeds n. A binding may point to several objects.
structure Use where
  nested : Nat
  depth : Nat
  binding : Nat

def roots (objects : Nat → List Nat) (uses : List Use) : List Nat :=
  uses.flatMap fun u => if u.nested < u.depth then objects u.binding else []

theorem exactRoots (objects uses i) :
    i ∈ roots objects uses ↔
      ∃ u ∈ uses, u.nested < u.depth ∧ i ∈ objects u.binding := by
  simp [roots, List.mem_flatMap, apply_ite (fun xs => i ∈ xs)]

-- Missing points-to evidence must not look like an empty capture set.
def complete (objects : Nat → List Nat) (uses : List Use) :=
  uses.all fun u => decide (u.depth ≤ u.nested) || !(objects u.binding).isEmpty

def check (objects uses ambient edges region obj) :=
  complete objects uses && isolated (roots objects uses ++ ambient) edges region obj

theorem excludes {objects uses ambient edges region obj}
    (h : check objects uses ambient edges region obj = true)
    {u : Use} (member : u ∈ uses) (free : u.nested < u.depth) :
    objects u.binding ≠ [] ∧ ∀ i ∈ objects u.binding, i ≠ obj := by
  obtain ⟨hd, hi⟩ := Bool.and_eq_true_iff.mp h
  constructor
  · have ok := List.all_eq_true.mp hd u member
    simp [Nat.not_le.mpr free] at ok
    exact ok
  · intro i mem
    apply outside hi
    exact .root (List.mem_append_left _ ((exactRoots _ _ _).mpr ⟨u,member,free,mem⟩))

theorem preserves {objects uses ambient edges region obj}
    (h : check objects uses ambient edges region obj = true)
    (key start xs) (bounded : ∀ e ∈ xs,
      confined (roots objects uses ++ ambient) edges e) :
    KeywordEffects.must obj key start xs = start :=
  stable (Bool.and_eq_true_iff.mp h).2 key start xs bounded

#print axioms preserves
#print axioms exactRoots
#print axioms excludes
end Sigfactory.KeywordCaptures
