import MemoOptional

namespace MemoBlock
open MemoResult MemoWrites Truthiness

-- Finite traces of a synchronous iterator with an inline block.
-- Yield results and the selected collection are hidden by the continuation.
inductive Step where
  | advance | leave | escape (value : Value) | raised
  | store (value : Value)

def run (finish : Value → Option Value) (field : Value) : List Step → Option Value
  | [] => finish field
  | .advance :: rest => run finish field rest
  | .leave :: _ => finish field
  | .escape v :: _ => some v
  | .raised :: _ => none
  | .store v :: rest => run finish v rest

-- Only writes reaching the continuation matter for this return proof.
def check (m : Nat) (field : Value) : List Step → Prop
  | [] | .leave :: _ => truth field = false ∨ tag field = .named m
  | .advance :: rest => check m field rest
  | .escape v :: _ => tag v = .named m
  | .raised :: _ => True
  | .store v :: rest => check m v rest

def valid (m : Nat) (result : Option Value) :=
  ∀ v, result = some v → tag v = .named m

theorem terminal (m : Nat) (arg : Option Value) (build : Value → Option Nat)
    (field : Value) :
    valid m (MemoOptional.evaluate m field arg build) ↔
      truth field = false ∨ tag field = .named m := by
  cases h : truth field <;> cases b : build (MemoOptional.bind arg) <;>
    simp [valid, MemoOptional.evaluate, h, b, tag]

theorem exact (m : Nat) (arg : Option Value) (build : Value → Option Nat)
    (steps : List Step) (field : Value) :
    valid m (run (fun x => MemoOptional.evaluate m x arg build) field steps) ↔
      check m field steps := by
  induction steps generalizing field with
  | nil => exact terminal m arg build field
  | cons s rest ih =>
    cases s with
    | advance => exact ih field
    | leave => exact terminal m arg build field
    | escape v => simp [run, check, valid]
    | raised => simp [run, check, valid]
    | store v => exact ih v

#print axioms exact
end MemoBlock
