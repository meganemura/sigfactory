namespace Chain.Relation

variable {Record : Type}

-- A query can return new instances. Preservation is at the level
-- of the model bound, without equality of rows or object identities.
inductive Rows (model : Record → Prop) : List Record → Prop where
  | materialize {xs} : (∀ r ∈ xs, model r) → Rows model xs
  | filter {xs ys} : Rows model xs → (∀ r ∈ ys, r ∈ xs) → Rows model ys

def Optional (model : Record → Prop) : Option Record → Prop
  | none => True
  | some r => model r

theorem members {model : Record → Prop} {xs} (h : Rows model xs) :
    ∀ r ∈ xs, model r := by
  induction h with
  | materialize ok => exact ok
  | filter _ subset ih => exact fun r mem => ih r (subset r mem)

theorem first {model : Record → Prop} {xs} (h : Rows model xs) :
    Optional model xs.head? := by
  cases xs with
  | nil => trivial
  | cons x tail => exact members h x (by simp)

theorem joined {a b : Record → Prop} {v : Option Record}
    (source : Optional a v ∨ Optional b v) :
    Optional (fun r => a r ∨ b r) v := by
  cases v with
  | none => trivial
  | some _ => exact source

theorem noRow (model : Record → Prop) :
    Rows model [] ∧ (List.head? ([] : List Record)) = none :=
  ⟨.materialize (by simp), rfl⟩

#print axioms first
#print axioms joined
#print axioms noRow
end Chain.Relation
