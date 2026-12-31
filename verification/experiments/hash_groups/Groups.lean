import Std

namespace HashGroups

variable {K V : Type} [DecidableEq K]

abbrev Table (K V : Type) := K → Option (List V)

def put (t : Table K V) (entry : K × List V) : Table K V :=
  fun k => if entry.1 = k then some ((t k).getD [] ++ entry.2) else t k

def parts (k : K) (entries : List (K × List V)) :=
  entries.flatMap fun e => if e.1 = k then e.2 else []

theorem contents (k : K) (t : Table K V) (entries : List (K × List V)) :
    (entries.foldl put t k).getD [] = (t k).getD [] ++ parts k entries := by
  induction entries generalizing t with
  | nil => simp [parts]
  | cons e es ih =>
    rw [List.foldl_cons, ih]
    by_cases h : e.1 = k <;> simp [put, parts, h]

theorem absent (k : K) (t : Table K V) (entries : List (K × List V)) :
    entries.foldl put t k = none ↔ t k = none ∧ k ∉ entries.map Prod.fst := by
  induction entries generalizing t with
  | nil => simp
  | cons e es ih =>
    rw [List.foldl_cons, ih]
    by_cases h : e.1 = k
    · simp [put, h]
    · simp [put, h, Ne.symm h]

theorem elements (k : K) (entries : List (K × List V)) (p : V → Prop)
    (valid : ∀ e ∈ entries, ∀ x ∈ e.2, p x)
    (x : V) (seen : x ∈ (entries.foldl put (fun _ => none) k).getD []) : p x := by
  rw [contents] at seen
  simp only [Option.getD_none, List.nil_append, parts, List.mem_flatMap] at seen
  obtain ⟨e, he, hx⟩ := seen
  split at hx
  · exact valid e he x hx
  · simp at hx

-- A key may determine the allowed element type. Even a present empty
-- batch needs a key witness.
theorem group_type (entries : List (K × List V)) (key : K → Prop)
    (value : K → V → Prop)
    (valid : ∀ e ∈ entries, key e.1 ∧ ∀ x ∈ e.2, value e.1 x)
    (k : K) (xs : List V) (found : entries.foldl put (fun _ => none) k = some xs) :
    key k ∧ ∀ x ∈ xs, value k x := by
  constructor
  · have witness : k ∈ entries.map Prod.fst := by
      apply Classical.byContradiction
      intro h
      have missing := (absent k (fun _ => none) entries).mpr ⟨rfl, h⟩
      rw [found] at missing
      contradiction
    obtain ⟨e, he, eq⟩ := List.mem_map.mp witness
    exact eq ▸ (valid e he).1
  · intro x hx
    have eq := contents k (fun _ => none) entries
    rw [found] at eq
    simp only [Option.getD_some, Option.getD_none, List.nil_append] at eq
    rw [eq] at hx
    obtain ⟨e, he, inside⟩ := List.mem_flatMap.mp hx
    split at inside
    · rename_i same
      exact same ▸ (valid e he).2 x inside
    · simp at inside

example : put (fun _ => none) (0, ([] : List Nat)) 0 = some [] := rfl

end HashGroups
