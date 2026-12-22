namespace Sigfactory.GuardedLocal

-- Normal paths only. old is sampled after guard evaluation.
-- The final read refers to the same local with no intervening rebinding.
def read {V : Type} (truthy : V → Bool) (guard : Bool) (old rhs : V) :=
  if guard && !truthy old then rhs else old

-- Each alternative is a feasible path, preserving correlations between
-- the guard, the old value and the RHS when it runs.
theorem exactCoverage {V : Type} (truthy : V → Bool)
    (path : Bool → V → V → Prop) (T : V → Prop) :
    (∀ g x y, path g x y → T (read truthy g x y)) ↔
    (∀ g x y, path g x y → (g = false ∨ truthy x = true) → T x) ∧
    (∀ x y, path true x y → truthy x = false → T y) := by
  constructor
  · intro h
    constructor
    · intro g x y p skip
      rcases skip with off | live
      · simpa [read, off] using h g x y p
      · simpa [read, live] using h g x y p
    · intro x y p empty
      simpa [read, empty] using h true x y p
  · rintro ⟨keep, write⟩ g x y p
    cases g with
    | false => exact keep false x y p (.inl rfl)
    | true =>
      cases hx : truthy x with
      | false => simpa [read, hx] using write x y p hx
      | true => simpa [read, hx] using keep true x y p (.inr hx)

theorem joined {V : Type} (truthy : V → Bool) (g : Bool) (x y : V)
    (T : V → Prop) (old : T x) (rhs : T y) : T (read truthy g x y) := by
  unfold read
  split <;> assumption

-- A non-falsey record or nil, followed by a successful record lookup.
theorem nullable {V : Type} (g : Bool) (x : Option V) (y : V)
    (record : V → Prop) (old : ∀ v, x = some v → record v) (rhs : record y) :
    ∀ v, read Option.isSome g x (some y) = some v → record v := by
  apply joined Option.isSome g x (some y) (fun z => ∀ v, z = some v → record v) old
  simpa using rhs

#print axioms exactCoverage
#print axioms nullable
end Sigfactory.GuardedLocal
