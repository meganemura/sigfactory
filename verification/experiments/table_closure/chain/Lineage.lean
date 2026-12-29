namespace Chain.Lineage
variable {S V : Type}

inductive Flow (source edge : S → S → Prop) (store : S → Option V → Prop) :
    S → Option V → Prop where
  | fresh {s} : Flow source edge store s none
  | inherited {w s v} : source w s → store w v → Flow source edge store s v
  | pass {s t v} : Flow source edge store s v → edge s t → Flow source edge store t v

theorem transport {source edge : S → S → Prop} {store : S → Option V → Prop}
    (ok : V → Prop) (writers : ∀ w s v, source w s → store w (some v) → ok v)
    {t x} (path : Flow source edge store t x) : x = none ∨ ∃ v, x = some v ∧ ok v := by
  induction path with
  | fresh => exact .inl rfl
  | @inherited w s v fromWriter write =>
    cases v with
    | none => exact .inl rfl
    | some y => exact .inr ⟨y, rfl, writers w s y fromWriter write⟩
  | pass _ _ ih => exact ih

#print axioms transport
end Chain.Lineage
