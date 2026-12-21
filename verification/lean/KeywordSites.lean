import KeywordFootprint

namespace Sigfactory.KeywordSites
open KeywordEffects

-- Program order. Each observation reads the same tracked location.
inductive Step where
  | observe
  | effect (e : Event)

def check (obj key : Nat) (present : Bool) : List Step → Bool
  | [] => true
  | .observe :: rest => present && check obj key present rest
  | .effect e :: rest => check obj key (update obj key present e) rest

-- An observation is indexed by the actual writes preceding it, newest first.
inductive Site : List Step → List Event → Prop where
  | here {rest} : Site (.observe :: rest) []
  | skip {rest xs} : Site rest xs → Site (.observe :: rest) xs
  | effect {rest xs e} : Site rest xs → Site (.effect e :: rest) (xs ++ [e])

theorem atSites (obj key start steps) :
    check obj key start steps = true ↔
      ∀ xs, Site steps xs →
        ∀ entries : Defaults.Named, Possible obj key start xs (entries.lookup key).isSome →
          KeywordRead.read false (some entries) key = KeywordRead.read true (some entries) key := by
  simp only [← afterWrites]
  induction steps generalizing start with
  | nil =>
    exact ⟨fun _ _ h => (by cases h), fun _ => rfl⟩
  | cons s rest ih =>
    cases s with
    | observe =>
      rw [check, Bool.and_eq_true, ih]
      constructor
      · intro h xs site
        cases site with
        | here => exact h.1
        | skip p => exact h.2 _ p
      · exact fun h => ⟨h _ .here, fun _ p => h _ (.skip p)⟩
    | effect e =>
      rw [check, ih]
      constructor
      · intro h xs site
        cases site with
        | effect p => simpa [must, List.foldr_append] using h _ p
      · intro h xs p
        simpa [must, List.foldr_append] using h _ (.effect (e := e) p)

#print axioms atSites
end Sigfactory.KeywordSites
