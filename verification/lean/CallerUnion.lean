import ParameterPositions
namespace Sigfactory.CallerUnion

-- Tags denote finite atomic alternatives. Explicit Ruby nil has its own tag.
inductive Input where
  | supplied (tags : List Nat)
  | omitted
  | unknown

def admitted (out : List Nat) : Input → Bool
  | .supplied tags => !tags.isEmpty && tags.all (out.contains ·)
  | _ => false

def alternatives : Input → List Nat
  | .supplied tags => tags
  | _ => []

def exactUnion (out : List Nat) (calls : List Input) : Bool :=
  !calls.isEmpty && calls.all (admitted out) &&
    out.all ((calls.flatMap alternatives).contains ·)

theorem covers (out : List Nat) (calls : List Input) (ok : exactUnion out calls = true)
    (call : Input) (seen : call ∈ calls) :
    ∃ tags, call = .supplied tags ∧ tags ≠ [] ∧ ∀ t ∈ tags, t ∈ out := by
  have h := List.all_eq_true.mp (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).2 call seen
  cases call <;> simp [admitted, List.all_eq_true] at h ⊢
  exact h

theorem justified (out : List Nat) (calls : List Input) (ok : exactUnion out calls = true)
    (t : Nat) (mem : t ∈ out) : ∃ c ∈ calls, t ∈ alternatives c := by
  have h := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 t mem
  simpa using h

theorem reuse (out : List Nat) (calls added : List Input)
    (ok : exactUnion out calls = true) :
    exactUnion out (calls ++ added) = true ↔ added.all (admitted out) = true := by
  constructor
  · intro h
    have both := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp h).1).2
    rw [List.all_append] at both
    exact (Bool.and_eq_true_iff.mp both).2
  · intro h
    obtain ⟨old, _⟩ := Bool.and_eq_true_iff.mp ok
    obtain ⟨ne, valid⟩ := Bool.and_eq_true_iff.mp old
    apply Bool.and_eq_true_iff.mpr
    constructor
    · cases calls <;> simp_all [List.all_append]
    · apply List.all_eq_true.mpr
      intro t mem
      obtain ⟨c, hc, ht⟩ := justified _ _ ok t mem
      apply List.contains_iff_mem.mpr
      exact List.mem_flatMap.mpr ⟨c, List.mem_append_left _ hc, ht⟩

#print axioms covers
open ParameterPositions

def evidence (args : List Input) : Option Nat → Input
  | none => .omitted
  | some index => args[index]?.getD .unknown

-- The list must cover this call. A runtime value must inhabit at least
-- one supplied alternative. Neither follows from private visibility.
theorem value_covered {α : Type} (denotes : Nat → α → Prop) (value : α)
    (s : Shape) (args : List Input) (used extra : Nat)
    (split : Split s args.length used extra) (slot : Slot) (i : Nat)
    (out : List Nat) (calls : List Input) (ok : exactUnion out calls = true)
    (seen : evidence args (atSlot s args.length slot i) ∈ calls)
    (typed : ∃ t ∈ alternatives (evidence args (reference s used extra slot i)), denotes t value) :
    ∃ t ∈ out, denotes t value := by
  rw [match_exact _ _ _ _ split] at seen
  obtain ⟨tags, eq, _, subset⟩ := covers _ _ ok _ seen
  rw [eq] at typed
  obtain ⟨t, mem, holds⟩ := typed
  exact ⟨t, subset t mem, holds⟩

theorem omitted_invalidates (out : List Nat) (calls : List Input)
    (ok : exactUnion out calls = true) :
    exactUnion out (calls ++ [.omitted]) = false := by
  have h := reuse out calls [.omitted] ok
  simpa [admitted] using h

#print axioms value_covered
#print axioms omitted_invalidates
#print axioms justified
#print axioms reuse
end Sigfactory.CallerUnion
