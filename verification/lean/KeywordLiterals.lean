import KeywordArguments

namespace Sigfactory.KeywordLiterals
open KeywordArguments KeywordReceiver WriteOrder

-- Payload tokens include encoding. Frozen pool identity is a separate input.
inductive Literal where
  | sym (token : Nat)
  | pooled (token pool : Nat)
  | mutableStr (token : Nat)
  deriving DecidableEq

inductive Ref where
  | sym (token : Nat)
  | pool (id : Nat)
  | fresh (id : Nat)
  deriving DecidableEq

def alloc : Literal → Nat
  | .mutableStr _ => 1
  | _ => 0

def refs : List Literal → Nat → List Ref
  | [], _ => []
  | .sym k :: xs, n => .sym k :: refs xs n
  | .pooled _ p :: xs, n => .pool p :: refs xs n
  | .mutableStr _ :: xs, n => .fresh n :: refs xs (n+1)

def shift (d : Nat) : Ref → Ref
  | .fresh n => .fresh (n+d)
  | other => other

theorem renamed (xs n d) : refs xs (n+d) = (refs xs n).map (shift d) := by
  induction xs generalizing n with
  | nil => rfl
  | cons x xs ih =>
    cases x <;> simp [refs, shift, Nat.add_right_comm n d 1, ih]

theorem aliases (d a b) : shift d a = shift d b ↔ a = b := by
  cases a <;> cases b <;> simp [shift]

-- State here is solely the next fresh allocation number.
def step (x : Literal) : Action := fun f n => ⟨.normal, f, n + alloc x, []⟩

theorem cost (xs : List Literal) (n f es) :
    ArgumentPrefix.execute ⟨.normal, f, n, es⟩ (xs.map step) =
      ⟨.normal, f, n + (xs.map alloc).sum, es⟩ := by
  induction xs generalizing n with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.map_cons, List.sum_cons]
    change ArgumentPrefix.execute (thenDo _ (step x)) _ = _
    simp [thenDo, step, ← Nat.add_assoc, ih]

theorem ready (xs : List Literal) (n f es receiver) :
    run ⟨.normal, f, n, es⟩ (fun _ => xs.map step) (.proceed receiver) =
      some ⟨.normal, f, n + (xs.map alloc).sum, es⟩ := by
  simp [run, cost]

#print axioms renamed
#print axioms aliases
#print axioms ready
end Sigfactory.KeywordLiterals
