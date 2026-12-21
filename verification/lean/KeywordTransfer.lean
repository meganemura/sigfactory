import KeywordFields

namespace Sigfactory.KeywordTransfer
open KeywordFields

-- One tracked field after alias resolution. Newest event first.
inductive Effect where
  | away
  | replace (value : Option Nat)
  | unknown

inductive Reaches (initial : Option Nat) : List Effect → Option Nat → Prop where
  | start : Reaches initial [] initial
  | away {xs v} : Reaches initial xs v → Reaches initial (.away :: xs) v
  | replace {xs} (v) : Reaches initial (.replace v :: xs) v
  | unknown {xs} (v) : Reaches initial (.unknown :: xs) v

def valid (tag : Nat → Nat) (allowed : List Nat) (v : Option Nat) :=
  v.any (fun n => allowed.contains (tag n))

def keeps (tag : Nat → Nat) (allowed : List Nat) (initial : Option Nat) : List Effect → Bool
  | [] => valid tag allowed initial
  | .away :: xs => keeps tag allowed initial xs
  | .replace v :: _ => valid tag allowed v
  | .unknown :: _ => false

theorem exact (tag allowed initial xs) :
    keeps tag allowed initial xs = true ↔
      ∀ v, Reaches initial xs v → valid tag allowed v = true := by
  induction xs with
  | nil => exact ⟨fun h _ r => (by cases r; exact h), fun h => h _ .start⟩
  | cons e xs ih =>
    cases e with
    | away =>
      rw [keeps, ih]
      exact ⟨fun h v r => (by cases r with | away p => exact h v p), fun h v p => h v (.away p)⟩
    | replace v =>
      exact ⟨fun h _ r => (by cases r; exact h), fun h => h v (.replace v)⟩
    | unknown =>
      exact ⟨fun h => by contradiction, fun h => h none (.unknown none)⟩

theorem entry (calls key tag allowed) :
    (∃ tags, infer calls key tag = some tags ∧ tags ⊆ allowed) ↔
    calls ≠ [] ∧ ∀ c ∈ calls, keeps tag allowed (get c key) [] = true := by
  rw [principal]
  have equivalence (v : Option Nat) : keeps tag allowed v [] = true ↔
      ∃ n, v = some n ∧ tag n ∈ allowed := by
    cases v <;> simp [keeps, valid]
  simp only [equivalence]

#print axioms exact
#print axioms entry
end Sigfactory.KeywordTransfer
