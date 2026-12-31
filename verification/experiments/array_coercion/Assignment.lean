namespace Assignment

variable {S V E : Type}

abbrev Eval (S V E : Type) := S → Except E V × S

-- The second phase includes conversion and target writes.
def assign (rhs : Eval S V E) (store : V → Eval S Unit E) : Eval S V E :=
  fun s =>
    match rhs s with
    | (.error e, t) => (.error e, t)
    | (.ok v, t) =>
      match store v t with
      | (.error e, u) => (.error e, u)
      | (.ok _, u) => (.ok v, u)

theorem preservesValue (rhs : Eval S V E) (store : V → Eval S Unit E)
    (s t u : S) (v : V) (hr : rhs s = (.ok v, t))
    (hw : store v t = (.ok (), u)) :
    assign rhs store s = (.ok v, u) := by
  simp [assign, hr, hw]

theorem preservesFailure (rhs : Eval S V E) (store : V → Eval S Unit E)
    (s t u : S) (v : V) (e : E) (hr : rhs s = (.ok v, t))
    (hw : store v t = (.error e, u)) :
    assign rhs store s = (.error e, u) := by
  simp [assign, hr, hw]

-- The observed state excludes dead local targets.
theorem eraseDeadWrites (rhs : Eval S V E) (store : V → Eval S Unit E)
    (frame : ∀ v t, store v t = (.ok (), t)) : assign rhs store = rhs := by
  funext s
  unfold assign
  cases h : rhs s with
  | mk result t =>
    cases result <;> simp [frame]

end Assignment

namespace Selection

-- An ordinary selector may return no row or one of the input rows.
-- A block escape need not satisfy this premise.
theorem safeResult {V : Type} (safe : Option V → Prop) (rows : List V)
    (emptySafe : safe none) (rowSafe : ∀ v ∈ rows, safe (some v))
    (result : Option V) (selects : ∀ v, result = some v → v ∈ rows) :
    safe result := by
  cases result with
  | none => exact emptySafe
  | some v => exact rowSafe v (selects v rfl)

end Selection
