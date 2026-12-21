import EarlyExit

namespace NilGuard
open MethodInput

-- A path records the result required to enter the arm or evaluate
-- the right operand. Only a standard nil? (and standard ! when used)
-- is modeled. The checked slot must survive until the read.
structure Path where
  negated : Bool
  taken : Bool
  slot : Nat
  writes : List Nat

def accepted (p : Path) :=
  (p.taken == p.negated) && decide (p.slot ∉ p.writes)

def runWrites (env : Nat → Nat) (value : Nat → Nat) : List Nat → Nat → Nat
  | [] => env
  | i :: rest => runWrites (fun j => if j = i then value i else env j) value rest

theorem unchanged (env value : Nat → Nat) (slot : Nat) (writes : List Nat)
    (ok : slot ∉ writes) : runWrites env value writes slot = env slot := by
  induction writes generalizing env with
  | nil => rfl
  | cons i rest ih =>
    simp only [List.mem_cons, not_or] at ok
    simp [runWrites, ih _ ok.2, ok.1]

def test (v : Values) (negated : Bool) (obj : Nat) :=
  xor negated (decide (obj = v.nilRef))

theorem nonNil (p : Path) (ok : accepted p = true) (v : Values)
    (env value : Nat → Nat) (hit : test v p.negated (env p.slot) = p.taken) :
    let current := runWrites env value p.writes p.slot
    current = env p.slot ∧ current ≠ v.nilRef := by
  simp only [accepted, Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq] at ok
  rw [show p.taken = p.negated from ok.1] at hit
  have same := unchanged env value p.slot p.writes ok.2
  refine ⟨same, ?_⟩
  rw [same]
  intro h
  cases hn : p.negated <;> simp [test, h, hn] at hit

theorem narrow (p : Path) (ok : accepted p = true) (v : Values)
    (env value : Nat → Nat) (hit : test v p.negated (env p.slot) = p.taken)
    (input : v.has ⟨true, false, true, false⟩ (env p.slot)) :
    v.has .text (runWrites env value p.writes p.slot) := by
  obtain ⟨same, ne⟩ := nonNil p ok v env value hit
  rw [same] at ne ⊢
  exact ((optionalText v _).mp input).resolve_right ne

theorem caller {b} (safe : Safe b ⟨true, false, true, false⟩) (p : Path) (ok : accepted p = true)
    (v : Values) (env value : Nat → Nat) (hit : test v p.negated (env p.slot) = p.taken)
    (run : Returns v b (env p.slot)) :
    v.has .text (runWrites env value p.writes p.slot) :=
  narrow p ok v env value hit (safe v _ run)

-- A Rack header may be absent. Destructuring an array of strings at
-- a missing position likewise yields nil.
def readText (v : Values) (s : Option String) := (s.map v.string).getD v.nilRef

theorem fromText (p : Path) (ok : accepted p = true) (v : Values)
    (env value : Nat → Nat) (hit : test v p.negated (env p.slot) = p.taken)
    (s : Option String) (input : env p.slot = readText v s) :
    v.has .text (runWrites env value p.writes p.slot) := by
  apply narrow p ok v env value hit
  rw [input, optionalText]
  cases s with
  | none => exact .inr rfl
  | some t => exact .inl (v.stringOk t)

theorem splitField (p : Path) (ok : accepted p = true) (v : Values)
    (env value : Nat → Nat) (hit : test v p.negated (env p.slot) = p.taken)
    (fields : List String) (i : Nat) (input : env p.slot = readText v fields[i]?) :
    v.has .text (runWrites env value p.writes p.slot) :=
  fromText p ok v env value hit _ input

example : accepted ⟨false, false, 0, [1, 0]⟩ = false := by decide
example : accepted ⟨false, true, 0, []⟩ = false := by decide
#print axioms narrow
end NilGuard
