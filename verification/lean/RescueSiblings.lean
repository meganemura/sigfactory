import RescueEffects
namespace Sigfactory.RescueSiblings
open RescueOrder

-- A class-only path ends at a root with no parent. Its parent sequence
-- is the tail of the path followed by none.
def Chain (parent : Nat → Option Nat) (xs : List Nat) :=
  xs.Nodup ∧ xs.map parent = xs.tail.map some ++ [none]

theorem unique (parent : Nat → Option Nat) (xs : List Nat) (h : Chain parent xs)
    (a b : Nat) (ha : a ∈ xs) (hb : b ∈ xs) (same : parent a = parent b) :
    a = b := by
  have nd : (xs.map parent).Nodup := by
    rw [h.2, List.nodup_append]
    refine ⟨h.1.tail.map some (by simp), by simp, ?_⟩
    simp [-List.map_tail]
  clear h
  induction xs with
  | nil => contradiction
  | cons x xs ih =>
    simp only [List.map_cons, List.nodup_cons] at nd
    rcases List.mem_cons.mp ha with rfl | h1 <;> rcases List.mem_cons.mp hb with rfl | hb
    · rfl
    · exact False.elim (nd.1 (same.symm ▸ List.mem_map_of_mem hb))
    · exact False.elim (nd.1 (same ▸ List.mem_map_of_mem h1))
    · exact ih h1 hb nd.2

def clause (path : Nat → List Nat) (id output : Nat) : Clause :=
  ⟨fun k => (path k).contains id, output⟩

theorem preserve (parent : Nat → Option Nat) (path : Nat → List Nat)
    (k : Nat) (h : Chain parent (path k)) (pre post : List Clause)
    (a b u v : Nat) (different : a ≠ b) (same : parent a = parent b) :
    first k (pre ++ clause path a u :: clause path b v :: post) =
    first k (pre ++ clause path b v :: clause path a u :: post) := by
  apply Classical.byContradiction
  intro diff
  obtain ⟨_, ha, hb, _⟩ := (swap ..).mp diff
  simp [clause] at ha hb
  exact different (unique parent _ h a b ha hb same)

#print axioms preserve
end Sigfactory.RescueSiblings
