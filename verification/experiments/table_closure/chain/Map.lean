namespace Chain.Map

variable {Key Value : Type}
abbrev Table (K V : Type) := K → Option V

def Safe (ok : Value → Prop) (m : Table Key Value) :=
  ∀ k v, m k = some v → ok v

def overlay (high low : Table Key Value) : Table Key Value :=
  fun k => match high k with
    | some v => some v
    | none => low k

theorem merged {ok : Value → Prop} {high low : Table Key Value}
    (h : Safe ok high) (l : Safe ok low) : Safe ok (overlay high low) := by
  intro k v eq
  unfold overlay at eq
  split at eq
  · rename_i x hx
    cases eq
    exact h k _ hx
  · exact l k v eq

inductive Build (ok : Value → Prop) : Table Key Value → Prop where
  | source {m} : Safe ok m → Build ok m
  | merge {a b} : Build ok a → Build ok b → Build ok (overlay a b)
  | transform {m n} : Build ok m →
      (∀ k v, n k = some v → ok v ∨ ∃ j, m j = some v) → Build ok n

theorem allKeys {ok : Value → Prop} {m : Table Key Value}
    (built : Build ok m) : Safe ok m := by
  induction built with
  | source h => exact h
  | merge _ _ a b => exact merged a b
  | transform _ step ih =>
    intro k v h
    rcases step k v h with new | ⟨j, old⟩
    · exact new
    · exact ih j v old

theorem read {ok result : Value → Prop} {m : Table Key Value}
    (built : Build ok m) (missing : Value) (convert : Value → Value)
    (none : result missing) (present : ∀ v, ok v → result (convert v)) (k : Key) :
    result ((m k).elim missing convert) := by
  cases h : m k with
  | none => exact none
  | some v => exact present v (allKeys built k v h)

#print axioms merged
#print axioms allKeys
#print axioms read
end Chain.Map
