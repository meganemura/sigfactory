import KeywordResult
namespace Sigfactory.RecordMerge

-- One key, distinguished absence and present nil (token zero).
abbrev Cell := Option Nat
abbrev Heap := Nat → Cell

def choose (base patch : Cell) := patch.or base

def merge (heap : Heap) (src dst : Nat) (patch : Cell) : Heap :=
  fun i => if i = dst then choose (heap src) patch else heap i

theorem original (heap src dst patch) (fresh : src ≠ dst) :
    merge heap src dst patch src = heap src := by simp [merge, fresh]

theorem result (heap src dst patch) :
    merge heap src dst patch dst = choose (heap src) patch := by simp [merge]

-- Input alternatives are independent. Presence of a right key suppresses
-- every old value, including when the new value is nil.
def possible (base patch : List Cell) : List Cell :=
  patch.flatMap fun p => match p with
    | none => base
    | some v => if base.isEmpty then [] else [some v]

theorem membership (base patch z) : z ∈ possible base patch ↔
    ∃ p ∈ patch, ∃ b ∈ base, choose b p = z := by
  simp only [possible, List.mem_flatMap]
  apply exists_congr
  intro p
  apply and_congr_right
  intro _
  cases p with
  | none => simp [choose]
  | some v => cases base <;> simp [choose, eq_comm]

theorem exact (base patch tag allowed) :
    (possible base patch).all (KeywordResult.returns tag allowed) = true ↔
      ∀ p ∈ patch, ∀ b ∈ base, KeywordResult.returns tag allowed (choose b p) = true := by
  rw [List.all_eq_true]
  constructor
  · exact fun h p hp b hb => h _ ((membership ..).mpr ⟨p, hp, b, hb, rfl⟩)
  · intro h z hz
    obtain ⟨p, hp, b, hb, rfl⟩ := (membership ..).mp hz
    exact h p hp b hb

#print axioms original
#print axioms exact
end Sigfactory.RecordMerge
