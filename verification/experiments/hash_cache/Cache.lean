namespace HashCache

variable {V : Type}

inductive Action (V : Type) where
  | mutate
  | rebind (v : V)
  | stop
  | escape (v : V)

-- The second component records a write to the cache, if any.
def run : List (Action V) → V → V × Option V
  | [], x => (x, some x)
  | .mutate :: rest, x => run rest x
  | .rebind y :: rest, _ => run rest y
  | .stop :: _, x => (x, some x)
  | .escape y :: _, _ => (y, none)

def accepts (P : V → Prop) : List (Action V) → V → Prop
  | [], x => P x
  | .mutate :: rest, x => accepts P rest x
  | .rebind y :: rest, _ => accepts P rest y
  | .stop :: _, x => P x
  | .escape y :: _, _ => P y

theorem exact_result (P : V → Prop) (xs : List (Action V)) (x : V) :
    accepts P xs x ↔ P (run xs x).1 := by
  induction xs generalizing x with
  | nil => rfl
  | cons a xs ih => cases a <;> simp [accepts, run, ih]

theorem write_matches (xs : List (Action V)) (x v : V)
    (h : (run xs x).2 = some v) : (run xs x).1 = v := by
  induction xs generalizing x with
  | nil => simpa [run] using h
  | cons a xs ih =>
    cases a <;> simp [run] at h ⊢
    all_goals first | exact h | exact ih _ h

def lookup (truth : V → Bool) (old fresh : V) (xs : List (Action V)) :=
  if truth old then (old, none) else run xs fresh

theorem safe (P : V → Prop) (truth : V → Bool) (old fresh : V) (xs : List (Action V))
    (hit : truth old = true → P old)
    (miss : truth old = false → accepts P xs fresh) :
    let result := lookup truth old fresh xs
    P result.1 ∧ ∀ v, result.2 = some v → P v := by
  cases e : truth old with
  | true => simp [lookup, e, hit e]
  | false =>
    have h := (exact_result P xs fresh).mp (miss e)
    simp only [lookup, e, Bool.false_eq_true, ↓reduceIte]
    exact ⟨h, fun v hv => (write_matches xs fresh v hv) ▸ h⟩

theorem preserves_identity (xs : List (Action V)) (fresh : V)
    (h : ∀ a ∈ xs, a = .mutate ∨ a = .stop) :
    run xs fresh = (fresh, some fresh) := by
  induction xs with
  | nil => rfl
  | cons a xs ih =>
    rcases h a (by simp) with rfl | rfl
    · exact ih (fun b hb => h b (by simp [hb]))
    · rfl

end HashCache
