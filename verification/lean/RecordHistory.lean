import RecordWidth

namespace Sigfactory.RecordHistory
open RecordMerge RecordWidth KeywordTransfer

def known : Cell → Evidence
  | none => .absent
  | some n => .required [n]

-- Newest first. Unknown initial contents can use an oldest unknown event.
def summary (initial : Cell) : List Effect → Evidence
  | [] => known initial
  | .away :: xs => summary initial xs
  | .replace v :: _ => known v
  | .unknown :: _ => .unlisted

theorem knownExact (v z : Cell) : admits (known v) z ↔ z = v := by
  cases v <;> simp [admits, known]

theorem correspondence (initial xs z) :
    admits (summary initial xs) z ↔ Reaches initial xs z := by
  induction xs with
  | nil =>
    rw [summary, knownExact]
    constructor
    · rintro rfl; exact .start
    · intro h; cases h; rfl
  | cons e xs ih =>
    cases e with
    | away =>
      rw [summary, ih]
      exact ⟨fun h => .away h, fun h => (by cases h; assumption)⟩
    | replace v =>
      rw [summary, knownExact]
      constructor
      · rintro rfl; exact .replace _
      · intro h; cases h; rfl
    | unknown => exact ⟨fun _ => .unknown _, fun _ => trivial⟩

def absent (initial xs) :=
  match summary initial xs with
  | .absent => true
  | _ => false

theorem preservesAll (initial xs) :
    absent initial xs = true ↔
      ∀ p, Reaches initial xs p → ∀ b, choose b p = b := by
  simp only [← correspondence]
  unfold absent
  have shape : ∀ ys, summary initial ys = .unlisted ∨ ∃ v, summary initial ys = known v := by
    intro ys
    induction ys with
    | nil => exact .inr ⟨_, rfl⟩
    | cons e ys ih =>
      cases e with
      | away => exact ih
      | replace v => exact .inr ⟨_, rfl⟩
      | unknown => exact .inl rfl
  rcases shape xs with h | ⟨v,h⟩
  · rw [h]
    exact ⟨fun h => by contradiction, fun all => by have := all (some 0) trivial none; contradiction⟩
  · rw [h]
    simp only [knownExact]
    cases v with
    | none => simp [known, choose]
    | some n =>
      exact ⟨fun h => by contradiction, fun all => by have := all _ rfl none; contradiction⟩

theorem merged (base : List Cell) (ne : base ≠ []) (initial xs out)
    (ok : bound base (summary initial xs) = some out) (z : Cell) :
    z ∈ out ↔ ∃ b ∈ base, ∃ p, Reaches initial xs p ∧ choose b p = z := by
  rw [precise base ne _ out ok]
  simp only [correspondence]

#print axioms preservesAll
#print axioms merged
end Sigfactory.RecordHistory
