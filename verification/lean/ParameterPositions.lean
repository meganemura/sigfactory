import Positionals
namespace Sigfactory.ParameterPositions

-- Counts alone permit a non-greedy split. Ruby fills optionals before rest.
def Split (s : Shape) (n used extra : Nat) : Prop :=
  used ≤ s.optional ∧ (extra = 0 ∨ s.rest = true) ∧
  (extra = 0 ∨ used = s.optional) ∧ n = s.required + used + extra + s.trailing

def filled (s : Shape) (n : Nat) := min (n - lower s) s.optional

theorem greedy (s : Shape) (n : Nat) (h : Accepts s n) :
    Split s n (filled s n) (n - lower s - filled s n) := by
  have b := (bounds s n).mp h
  unfold upper lower at b
  unfold Split filled lower
  rcases b.2 with hr | hu
  · exact ⟨by omega, Or.inr hr, by omega, by omega⟩
  · exact ⟨by omega, Or.inl (by omega), by omega, by omega⟩

inductive Slot where
  | pre | opt | post

def atSlot (s : Shape) (n : Nat) (slot : Slot) (i : Nat) : Option Nat :=
  match slot with
  | .pre => if i < s.required then some i else none
  | .opt => if i < filled s n then some (s.required + i) else none
  | .post => if i < s.trailing then some (n - s.trailing + i) else none

def reference (s : Shape) (used extra : Nat) (slot : Slot) (i : Nat) : Option Nat :=
  match slot with
  | .pre => if i < s.required then some i else none
  | .opt => if i < used then some (s.required + i) else none
  | .post => if i < s.trailing then some (s.required + used + extra + i) else none

theorem match_exact (s : Shape) (n used extra : Nat) (h : Split s n used extra)
    (slot : Slot) (i : Nat) :
    atSlot s n slot i = reference s used extra slot i := by
  unfold Split at h
  have count : filled s n = used := by unfold filled lower; omega
  have start : n - s.trailing = s.required + used + extra := by omega
  cases slot <;> simp [atSlot, reference, count, start]

#print axioms greedy
#print axioms match_exact
end Sigfactory.ParameterPositions
