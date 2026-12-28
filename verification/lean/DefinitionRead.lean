namespace Sigfactory.DefinitionRead

/-- The selector test is supplied by the source language, including its
regular expressions. None means the writer can choose any selector. -/
structure Write where
  owners : Option (List String)
  side : Option Bool
  selector : Option Bool

structure Read where
  owners : List String
  side : Option Bool

def hits (w : Write) (r : Option Read) : Bool :=
  w.selector.getD true &&
    match r with
    | none => true
    | some q =>
      (w.side.isNone || w.side == q.side) &&
      match w.owners with
      | none => true
      | some os => q.owners.any (os.contains ·)

/-- The slot read has a concrete owner, side and selector. A writer that
can reach it cannot be discarded. Input coverage is a separate obligation. -/
theorem reaches (w : Write) (q : Read) (owner : String) (side : Bool)
    (readOwner : owner ∈ q.owners) (readSide : q.side = some side)
    (writeOwner : ∀ os, w.owners = some os → owner ∈ os)
    (writeSide : w.side = none ∨ w.side = some side)
    (name : w.selector ≠ some false) : hits w (some q) = true := by
  have sel : w.selector.getD true = true := by
    cases h : w.selector with
    | none => rfl
    | some b => cases b <;> simp_all
  have sides : (w.side.isNone || w.side == q.side) = true := by
    rcases writeSide with h | h <;> simp [h, readSide]
  unfold hits
  simp only [sel, Bool.true_and, sides]
  cases h : w.owners with
  | none => rfl
  | some os => exact List.any_eq_true.mpr ⟨owner, readOwner, by simp [writeOwner os h]⟩

end Sigfactory.DefinitionRead
