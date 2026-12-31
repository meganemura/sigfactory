namespace DataUpdates

variable {Key Ref : Type}

abbrev Patch (K R : Type) := K → Option R

def applyPatch (row : Key → Ref) (p : Patch Key Ref) (k : Key) : Ref :=
  (p k).getD (row k)

/-- Search a chronological history from the end. A stored nil is a reference,
    whereas none means the key was omitted. -/
def latest (k : Key) : List (Patch Key Ref) → Option Ref
  | [] => none
  | p :: ps => (latest k ps).or (p k)

theorem read (row : Key → Ref) (ps : List (Patch Key Ref)) (k : Key) :
    ps.foldl applyPatch row k = (latest k ps).getD (row k) := by
  induction ps generalizing row with
  | nil => rfl
  | cons p ps ih =>
    rw [List.foldl_cons, ih, latest]
    cases latest k ps <;> rfl

/-- At observation time, only the surviving reference for each key needs
    evidence. Even a retained reference may now have different contents. -/
theorem valid (row : Key → Ref) (ps : List (Patch Key Ref))
    (ok : Key → Ref → Prop) :
    (∀ k, ok k (ps.foldl applyPatch row k)) ↔
    (∀ k, latest k ps = none → ok k (row k)) ∧
    (∀ k r, latest k ps = some r → ok k r) := by
  simp only [read]
  constructor
  · intro h
    constructor
    · intro k e
      simpa [e] using h k
    · intro k r e
      simpa [e] using h k
  · rintro ⟨keep, replace⟩ k
    cases e : latest k ps with
    | none => exact keep k e
    | some r => exact replace k r e

end DataUpdates
