namespace DataProjection

variable {K V T : Type} [DecidableEq K]

def lookup (k : K) : List (K × V) → Option V
  | [] => none
  | (name, v) :: rest => if k = name then some v else lookup k rest

/-- A missing fact leaves the field unspecified. -/
def agrees (tag : V → T) (facts : K → Option T) (row : List (K × V)) : Prop :=
  ∀ k t, facts k = some t → ∃ v, lookup k row = some v ∧ tag v = t

/-- Key selection on the returned row has to preserve each claimed slot. -/
theorem transport (tag : V → T) (facts : K → Option T) (slots output : List (K × V))
    (valid : agrees tag facts slots)
    (project : ∀ k t, facts k = some t → lookup k output = lookup k slots) :
    agrees tag facts output := by
  intro k t known
  obtain ⟨v, hv, ht⟩ := valid k t known
  exact ⟨v, (project k t known).trans hv, ht⟩

def readings (reader : K → V) (slots : List (K × V)) : List (K × V) :=
  slots.map fun e => (e.1, reader e.1)

theorem read_key (reader : K → V) (slots : List (K × V)) (k : K) :
    lookup k (readings reader slots) = (lookup k slots).map (fun _ => reader k) := by
  induction slots with
  | nil => rfl
  | cons e rest ih =>
    rcases e with ⟨n, v⟩
    by_cases h : k = n
    · simp [readings, lookup, h]
    · simp only [readings, List.map_cons, lookup, ite_eq_right h]
      exact ih

/-- Reader predictions are exact on all present keys precisely when the
    reader has the stored tag there. Equality of values is unnecessary. -/
theorem reader_iff (tag : V → T) (reader : K → V) (slots : List (K × V)) :
    (∀ k, (lookup k (readings reader slots)).map tag = (lookup k slots).map tag) ↔
    (∀ k v, lookup k slots = some v → tag (reader k) = tag v) := by
  constructor
  · intro same k v hv
    simpa [read_key, hv] using same k
  · intro align k
    rw [read_key]
    cases h : lookup k slots with
    | none => rfl
    | some v => simp [align k v h]

#print axioms transport
#print axioms reader_iff
end DataProjection
