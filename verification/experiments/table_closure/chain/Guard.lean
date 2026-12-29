namespace Chain.Guard

variable {State Value : Type}

-- A prefix may return early or select a continuation after mutation.
inductive Exit (S V : Type) where
  | early (value : V)
  | proceed (state : S) (branch : Bool)

inductive Run (before : State → Exit State Value → Prop)
    (tail : State → Bool → Value → Prop) : State → Value → Prop where
  | early {s v} : before s (.early v) → Run before tail s v
  | later {s t b v} : before s (.proceed t b) → tail t b v → Run before tail s v

theorem result (before : State → Exit State Value → Prop)
    (tail : State → Bool → Value → Prop)
    (pre post : State → Prop) (ok : Value → Prop)
    (returns : ∀ s v, pre s → before s (.early v) → ok v)
    (frame : ∀ s t b, pre s → before s (.proceed t b) → post t)
    (branches : ∀ t b v, post t → tail t b v → ok v)
    {s v} (start : pre s) (run : Run before tail s v) : ok v := by
  cases run with
  | early h => exact returns s v start h
  | later h next => exact branches _ _ v (frame s _ _ start h) next

-- A discarded expression can still change what the tail reads.
theorem mutation :
    Run (fun (_ : Bool) e => e = .proceed false true)
      (fun t _ v => v = t) true false ∧
    (∀ b v : Bool, (fun t (_ : Bool) w => w = t) true b v → v = true) ∧
    false ≠ true :=
  ⟨.later rfl rfl, fun _ _ h => h, by decide⟩

#print axioms result
#print axioms mutation
end Chain.Guard
