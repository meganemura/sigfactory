import ConstructorOrder
namespace Sigfactory.ConstructorFreeze
open ConstructorOrder

-- The parent can return or raise a non-freeze exception. A delayed
-- write may itself fail and expose the frozen receiver to the caller.
structure Parent where
  result : Result
  frozen : Bool

inductive Exit where
  | success | parentError | frozenError
  deriving DecidableEq

structure View where
  exit : Exit
  events : List Nat
  published : Bool
  visible : Option (Nat × Bool)
  deriving DecidableEq

def view (p : Parent) : View :=
  ⟨if p.result.exit.isSome then .success else .parentError,
   p.result.events, p.result.escaped,
   if p.result.exit.isSome || p.result.escaped then some (p.result.field,p.frozen) else none⟩

def delayed (value : Nat) (p : Parent) : View :=
  if p.result.exit.isSome && p.frozen then
    ⟨.frozenError,p.result.events,p.result.escaped,some (p.result.field,true)⟩
  else view ⟨after value p.result,p.frozen⟩

theorem fails (value : Nat) (p : Parent) :
    (delayed value p).exit = .frozenError ↔
      p.result.exit.isSome = true ∧ p.frozen = true := by
  unfold delayed
  split
  · simp_all
  · simp_all [view]; split <;> simp_all

theorem exact (value : Nat) (pre post : Parent) :
    view pre = delayed value post ↔
      unchanged value pre.result post.result ∧
      (post.result.exit.isSome = true → post.frozen = false) ∧
      ((pre.result.exit.isSome || pre.result.escaped) = true →
        pre.frozen = post.frozen) := by
  obtain ⟨⟨x,f,t,e⟩,a⟩ := pre
  obtain ⟨⟨y,g,u,d⟩,b⟩ := post
  cases x <;> cases y <;> cases e <;> cases d <;> cases b <;>
    simp [view, delayed, unchanged, after, and_assoc]

#print axioms exact
#print axioms fails
end Sigfactory.ConstructorFreeze
