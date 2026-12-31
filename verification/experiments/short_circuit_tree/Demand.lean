namespace Demand
inductive V where
  | nilV | falseV | trueV | other
  deriving DecidableEq

def truth : V → Bool
  | .nilV | .falseV => false
  | _ => true

structure Need where
  noNil : Bool
  noOther : Bool

def accepts (need : Need) : V → Bool
  | .nilV => !need.noNil
  | .other => !need.noOther
  | _ => true

def left (need : Need) (isAnd : Bool) : Need :=
  if isAnd then ⟨need.noNil, false⟩ else ⟨false, need.noOther⟩

-- A left value only has to satisfy the demand if it can escape.
theorem exact_left (need : Need) (isAnd : Bool) (v : V) :
    accepts (left need isAnd) v = true ↔
    (truth v ≠ isAnd → accepts need v = true) := by
  cases isAnd <;> cases v <;> simp [accepts, left, truth]

-- Only evaluated occurrences are recorded.
inductive Trace where
  | result (v : V)
  | stop (isAnd : Bool) (lhs : Trace)
  | next (isAnd : Bool) (lhs rhs : Trace)

def value : Trace → V
  | .result v => v
  | .stop _ l => value l
  | .next _ _ r => value r

def valid : Trace → Prop
  | .result _ => True
  | .stop op l => valid l ∧ truth (value l) ≠ op
  | .next op l r => valid l ∧ truth (value l) = op ∧ valid r

def check (need : Need) : Trace → Prop
  | .result v => accepts need v = true
  | .stop op l => check (left need op) l
  | .next op l r => check (left need op) l ∧ check need r

theorem exact_trace (t : Trace) (h : valid t) (n : Need) :
    check n t ↔ accepts n (value t) = true := by
  induction t generalizing n with
  | result v => rfl
  | stop op l ih =>
    obtain ⟨hl, hs⟩ := h
    rw [check, value, ih hl, exact_left]
    simp [hs]
  | next op l r il ir =>
    obtain ⟨hl, hs, hr⟩ := h
    rw [check, value, il hl, ir hr, exact_left]
    simp [hs]

theorem boolean_result (t : Trace) (h : valid t) :
    check ⟨true, true⟩ t ↔ value t = .falseV ∨ value t = .trueV := by
  rw [exact_trace t h]
  cases value t <;> simp [accepts]

end Demand
