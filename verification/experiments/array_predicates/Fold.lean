namespace ArrayPredicate

inductive Value where
  | absent | no | yes | other
  deriving DecidableEq

inductive Step where
  | give (v : Value)
  | escape (v : Value)

def truth : Value → Bool
  | .absent | .no => false
  | .yes | .other => true

def boolean (v : Value) : Prop := v = .no ∨ v = .yes

def bit (b : Bool) : Value := if b then .yes else .no

-- The decisive truth value is true for any? and false for all?.
def run (stop : Bool) : List Step → Value × Nat
  | [] => (bit (!stop), 0)
  | .escape v :: _ => (v, 1)
  | .give v :: xs =>
    if truth v = stop then (bit stop, 1)
    else
      let tail := run stop xs
      (tail.1, tail.2 + 1)

-- A break is reached only after a prefix of nondecisive ordinary results.
def passes (stop : Bool) : Step → Prop
  | .give v => truth v ≠ stop
  | .escape _ => False

def safe (stop : Bool) (xs : List Step) : Prop :=
  ∀ pre v post, xs = pre ++ .escape v :: post →
    (∀ x ∈ pre, passes stop x) → boolean v

theorem exact_result (stop : Bool) (xs : List Step) :
    boolean (run stop xs).1 ↔ safe stop xs := by
  induction xs with
  | nil =>
    constructor
    · intro _ pre v post h
      cases pre <;> simp at h
    · intro _
      cases stop <;> simp [run, bit, boolean]
  | cons x xs ih =>
    cases x with
    | escape w =>
      constructor
      · intro hw pre v post h hp
        cases pre with
        | nil => simp at h; exact h.1 ▸ (show boolean w from hw)
        | cons y ys =>
          simp at h
          exact False.elim (hp (.escape w) (by simp [h.1]))
      · intro h
        exact h [] w xs rfl (by simp)
    | give w =>
      constructor
      · intro h pre v post he hp
        cases pre with
        | nil => simp at he
        | cons y ys =>
          simp at he
          obtain ⟨rfl, rest⟩ := he
          have hn : truth w ≠ stop := hp (.give w) (by simp)
          simp [run, hn] at h
          exact ih.mp h ys v post rest (fun x hx => hp x (by simp [hx]))
      · intro h
        by_cases dec : truth w = stop
        · simp [run, dec]
          cases stop <;> simp [bit, boolean]
        · simp [run, dec]
          apply ih.mpr
          intro pre v post he hp
          apply h (.give w :: pre) v post (by simp [he])
          simpa [passes, dec] using hp
theorem ordinary (stop : Bool) (vs : List Value) :
    boolean (run stop (vs.map Step.give)).1 := by
  apply (exact_result _ _).mpr
  intro pre v post he _
  have h : Step.escape v ∈ vs.map Step.give := by rw [he]; simp
  simp at h

end ArrayPredicate
