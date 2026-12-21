import PermitDiff
namespace Sigfactory.PermitOrder
open PermitSuffix StrongParameters

def write (xs : List Nat) (k : Nat) :=
  if k ∈ xs then xs else xs ++ [k]

theorem preserved (a b : List Nat) (k : Nat) :
    write a k = write b k ↔ a = b ∨
      (k ∉ a ∧ a ++ [k] = b) ∨ (k ∉ b ∧ a = b ++ [k]) := by
  unfold write
  by_cases ha : k ∈ a <;> by_cases hb : k ∈ b
  · simp [ha, hb]
  · have ne : a ≠ b := fun e => hb (e ▸ ha)
    simp [ha, hb, ne]
  · have ne : a ≠ b := fun e => ha (e.symm ▸ hb)
    simp [ha, hb, ne]
  · have l : a ++ [k] ≠ b := fun e => hb (e ▸ (by simp : k ∈ a ++ [k]))
    have r : a ≠ b ++ [k] := fun e => ha (e.symm ▸ (by simp : k ∈ b ++ [k]))
    simp [ha, hb, l, r]

def events (names : Nat → Name) (scalarKeys filters : List Nat) :=
  filters.flatMap fun p =>
    (if p ∈ scalarKeys then [p] else []) ++
      scalarKeys.filter fun k => suffix (names p) (names k)

def order (names : Nat → Name) (scalarKeys filters : List Nat) :=
  (events names scalarKeys filters).foldl write []

theorem membership (xs start : List Nat) (k : Nat) :
    k ∈ xs.foldl write start ↔ k ∈ start ∨ k ∈ xs := by
  induction xs generalizing start with
  | nil => simp
  | cons x xs ih =>
    simp only [List.foldl_cons, ih, List.mem_cons, write]
    split
    · grind
    · simp [or_assoc]

theorem selected (names scalarKeys filters kind token k)
    (complete : ∀ i, i ∈ scalarKeys ↔ permittedScalar (kind i) = true) :
    k ∈ order names scalarKeys filters ↔
      (PermitTransfer.permit filters (parent names filters) kind token).fields k = some (token k) := by
  rw [order, membership, PermitSuffix.selected]
  simp only [events, List.mem_flatMap, List.mem_append, List.mem_filter]
  constructor
  · rintro (bad | ⟨p, hp, direct | ⟨hk, hs⟩⟩)
    · simp at bad
    · split at direct
      · simp at direct
        subst p
        exact ⟨.inl hp, (complete _).mp (by assumption)⟩
      · simp at direct
    · exact ⟨.inr ⟨p, hp, hs⟩, (complete _).mp hk⟩
  · rintro ⟨hk | ⟨p,hp,hs⟩, scalar⟩
    · exact .inr ⟨k,hk,.inl (by simp [(complete k).mpr scalar])⟩
    · exact .inr ⟨p,hp,.inr ⟨(complete k).mpr scalar, hs⟩⟩

#print axioms preserved
#print axioms selected
end Sigfactory.PermitOrder
