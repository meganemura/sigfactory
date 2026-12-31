namespace Shop.ShortCircuit

abbrev Value := Option Bool
abbrev Env := Nat → Value

inductive Expr where
  | var (i : Nat)
  | lit (v : Value)
  | both (l r : Expr)
  | either (l r : Expr)

def eval (env : Env) : Expr → Value
  | .var i => env i
  | .lit v => v
  | .both l r => if eval env l == some true then eval env r else eval env l
  | .either l r => if eval env l == some true then eval env l else eval env r

-- A condition can discard the distinction between false and nil.
def truth (env : Env) : Expr → Bool
  | .var i => env i == some true
  | .lit v => v == some true
  | .both l r => truth env l && truth env r
  | .either l r => truth env l || truth env r

-- In a result position, the left of && can return false or nil.
def present (env : Env) : Expr → Bool
  | .var i => (env i).isSome
  | .lit v => v.isSome
  | .both l r => if truth env l then present env r else present env l
  | .either l r => truth env l || present env r

theorem truth_exact (env : Env) (e : Expr) :
    truth env e = (eval env e == some true) := by
  induction e with
  | var | lit => rfl
  | both l r hl hr | either l r hl hr =>
    simp only [truth, eval, hl, hr]
    split <;> simp_all

theorem present_exact (env : Env) (e : Expr) :
    present env e = (eval env e).isSome := by
  induction e with
  | var | lit => rfl
  | both l r hl hr | either l r hl hr =>
    simp only [present, eval, truth_exact, hl, hr]
    split <;> simp_all

-- Every two distinct left results can be distinguished by some right
-- operand of &&, even when only nil versus non-nil is observed.
def probe (l r : Value) : Bool :=
  (if l == some true then r else l).isSome

theorem distinguish (a b : Value) :
    (probe a none = probe b none ∧ probe a (some true) = probe b (some true)) ↔ a = b := by
  cases a <;> cases b <;> simp [probe] <;> grind

def fallback (l r : Value) : Bool :=
  (if l == some true then l else r).isSome

theorem fallback_exact (a b : Value) :
    (∀ r, fallback a r = fallback b r) ↔ (a == some true) = (b == some true) := by
  constructor
  · intro same
    have h := same none
    cases a <;> cases b <;> simp [fallback] at * <;> grind
  · intro same r
    unfold fallback
    rw [same]
    split <;> simp_all

end Shop.ShortCircuit
