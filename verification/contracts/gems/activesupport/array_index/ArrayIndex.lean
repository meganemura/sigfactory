namespace Sigfactory.ArrayIndex

/-- One key lookup in the fresh table. A later assignment wins. -/
def lookup {α : Type} : List (Nat × α) → Nat → Option α
  | [], _ => none
  | (k, v) :: rest, key => (lookup rest key).or (if key = k then some v else none)

theorem stored_element {α : Type} (rows : List (Nat × α)) (key : Nat) (v : α)
    (h : lookup rows key = some v) : (key, v) ∈ rows := by
  induction rows with
  | nil => simp [lookup] at h
  | cons row rest ih =>
    obtain ⟨k, x⟩ := row
    simp only [lookup] at h
    cases e : lookup rest key with
    | some y =>
      simp [e] at h
      subst y
      exact List.mem_cons_of_mem _ (ih e)
    | none =>
      by_cases eq : key = k
      · subst k
        simp [e] at h
        simp [h]
      · simp [e, eq] at h

def rows := [(5, "first"), (4, "next"), (4, "last")]
def expected := [(lookup ([] : List (Nat × String)) 4).getD "empty",
                  (lookup rows 4).getD "", (lookup rows 5).getD "", "Enumerator"]
def signatures := ["() -> untyped", "[K] () { (E) -> K } -> ::Hash[K, E]"]

def agrees (seen written : List String) := decide (seen = expected ∧ written = signatures)

theorem agrees_sound (seen written : List String) (h : agrees seen written = true) :
    seen = expected ∧ written = signatures := by
  simpa [agrees] using h

end Sigfactory.ArrayIndex
