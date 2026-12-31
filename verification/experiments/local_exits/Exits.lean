namespace LocalExits

variable {V : Type}

inductive Step (V : Type) where
  | assign (v : V)
  | skip
  | leave (v : V)
  | fail

-- The handler receives the local at the point of failure.
def run (handler : V → Option V) : List (Step V) → V → Option V
  | [], x => some x
  | .assign v :: rest, _ => run handler rest v
  | .skip :: rest, x => run handler rest x
  | .leave v :: _, _ => some v
  | .fail :: _, x => handler x

def valid (P : V → Prop) (out : Option V) := ∀ v, out = some v → P v

-- Whether an incoming local is needed is determined by the first
-- assignment or abrupt exit, if any.
def need (P : V → Prop) (handler : V → Option V) : List (Step V) → V → Prop
  | [], x => P x
  | .assign v :: rest, _ => need P handler rest v
  | .skip :: rest, x => need P handler rest x
  | .leave v :: _, _ => P v
  | .fail :: _, x => valid P (handler x)

theorem exact_need (P : V → Prop) (handler : V → Option V)
    (steps : List (Step V)) (x : V) :
    need P handler steps x ↔ valid P (run handler steps x) := by
  induction steps generalizing x with
  | nil => simp [need, valid, run]
  | cons a rest ih =>
    cases a <;> simp [need, run, ih]
    all_goals simp [valid]

-- Check only paths leaving before the selected write. Reaching the
-- end of the prefix imposes no constraint on the old local.
def exits (P : V → Prop) (handler : V → Option V) : List (Step V) → V → Prop
  | [], _ => True
  | .assign v :: rest, _ => exits P handler rest v
  | .skip :: rest, x => exits P handler rest x
  | .leave v :: _, _ => P v
  | .fail :: _, x => valid P (handler x)

theorem dominates (P : V → Prop) (handler : V → Option V)
    (before after : List (Step V)) (x v : V)
    (early : exits P handler before x)
    (late : need P handler after v) :
    valid P (run handler (before ++ .assign v :: after) x) := by
  induction before generalizing x with
  | nil => exact (exact_need P handler after v).mp late
  | cons a rest ih =>
    cases a <;> simp [exits, run] at early ⊢
    · exact ih _ early
    · exact ih _ early
    · simpa [valid] using early
    · exact early

inductive Cleanup (V : Type) where
  | normal
  | leave (v : V)
  | fail

def finish (pending : Option V) : Cleanup V → Option V
  | .normal => pending
  | .leave v => some v
  | .fail => none

theorem exact_exit (P : V → Prop) (handler : V → Option V)
    (steps : List (Step V)) (x : V) (cleanup : Cleanup V) :
    valid P (finish (run handler steps x) cleanup) ↔
      match cleanup with
      | .normal => need P handler steps x
      | .leave v => P v
      | .fail => True := by
  cases cleanup <;> simp [finish, exact_need, valid]

end LocalExits
