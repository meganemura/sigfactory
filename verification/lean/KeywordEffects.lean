import KeywordRead
namespace Sigfactory.KeywordEffects
open KeywordHash

-- One observed location is an object ID and a symbol ID.
inductive Event where
  | write (obj key : Nat) (present : Bool)
  | havoc

def update (obj key : Nat) (old : Bool) : Event → Bool
  | .write o k v => if obj == o && key == k then v else old
  | .havoc => false

-- Histories are newest first. Unknown code may leave either result.
inductive Possible (obj key : Nat) (start : Bool) : List Event → Bool → Prop where
  | beginAt : Possible obj key start [] start
  | write {xs old} (o k : Nat) (v : Bool) (prev : Possible obj key start xs old) :
      Possible obj key start (.write o k v :: xs) (if obj == o && key == k then v else old)
  | havoc {xs old} (v : Bool) (prev : Possible obj key start xs old) :
      Possible obj key start (.havoc :: xs) v

def must (obj key : Nat) (start : Bool) (xs : List Event) :=
  xs.foldr (fun e old => update obj key old e) start

theorem witness (obj key start xs) :
    Possible obj key start xs (must obj key start xs) := by
  induction xs with
  | nil => exact .beginAt
  | cons e xs ih =>
    cases e with
    | write o k v => exact .write o k v ih
    | havoc => exact .havoc false ih

theorem exact (obj key start xs) : must obj key start xs = true ↔
    ∀ v, Possible obj key start xs v → v = true := by
  constructor
  · intro h v run
    induction run with
    | beginAt => exact h
    | havoc => contradiction
    | write o k v prev ih =>
      simp only [must, List.foldr_cons, update] at h
      split at h
      · rw [ite_eq_left (by assumption)]
        exact h
      · rw [ite_eq_right (by assumption)]
        exact ih h
  · exact fun h => h _ (witness obj key start xs)

-- Keys initially come from the successfully packed child arguments.
theorem initially (names : List Nat) (h : names ≠ []) (initial writes key obj) :
    must obj key (names.contains key) [] = true ↔
      KeywordRead.read false (pack names initial writes) key =
      KeywordRead.read true (pack names initial writes) key := by
  rw [KeywordRead.fetchDiff names h]
  simp [must]

#print axioms exact
#print axioms initially
end Sigfactory.KeywordEffects

namespace Sigfactory.KeywordEffects

theorem afterWrites (obj key start xs) :
    must obj key start xs = true ↔
      ∀ entries : Defaults.Named, Possible obj key start xs (entries.lookup key).isSome →
        KeywordRead.read false (some entries) key = KeywordRead.read true (some entries) key := by
  rw [exact]
  constructor
  · intro h entries run
    have ok := h _ run
    unfold KeywordRead.read
    cases e : entries.lookup key <;> simp [e] at ok ⊢
  · intro h v run
    cases v with
    | true => rfl
    | false =>
      have bad := h [] run
      contradiction

#print axioms afterWrites
end Sigfactory.KeywordEffects
