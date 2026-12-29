namespace Chain.FieldLookup
variable {B : Type}

-- A missing table entry is distinct from a known absence of the name.
inductive Entry (B : Type) where
  | gap
  | absent
  | found (body : B)

def first : List (Entry B) → Option B
  | [] => none
  | .gap :: _ => none
  | .absent :: rest => first rest
  | .found b :: _ => some b

theorem before {xs : List (Entry B)} {b : B} (h : first xs = some b) :
    ∃ pre post, xs = pre ++ .found b :: post ∧ ∀ e ∈ pre, e = .absent := by
  induction xs with
  | nil => contradiction
  | cons x xs ih =>
    cases x with
    | gap => contradiction
    | found v =>
      change some v = some b at h
      cases h
      exact ⟨[], xs, rfl, by simp⟩
    | absent =>
      obtain ⟨pre, post, eq, ok⟩ := ih h
      subst xs
      exact ⟨.absent :: pre, post, rfl, by simp only [List.forall_mem_cons]; exact ⟨trivial, ok⟩⟩

#print axioms before
end Chain.FieldLookup
