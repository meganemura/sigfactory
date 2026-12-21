import WriteOrder
namespace Sigfactory.ArgumentPrefix
open WriteOrder

-- Start with the receiver observation. Actions thread argument values
-- through the encoded state when later operations depend on them.
def execute (initial : Result) (actions : List Action) :=
  actions.foldl thenDo initial

theorem stopped (r : Result) (failed : r.exit ≠ .normal) (tail : List Action) :
    execute r tail = r := by
  induction tail with
  | nil => rfl
  | cons a rest ih =>
    change execute (thenDo r a) rest = r
    rw [firstFailure r a failed, ih]

theorem cutoff (r : Result) (front tail : List Action)
    (failed : (execute r front).exit ≠ .normal) :
    execute r (front ++ tail) = execute r front := by
  unfold execute
  rw [List.foldl_append]
  exact stopped _ failed _

-- Exact for arbitrary continuations. A particular pair can agree
-- even when the front succeeded.
theorem exact (r : Result) (front : List Action) :
    (∀ left right : List Action, execute r (front ++ left) = execute r (front ++ right)) ↔
      (execute r front).exit ≠ .normal := by
  constructor
  · intro all normal
    let fail : Action := fun f s => ⟨.rhsError, f, s, []⟩
    have h := congrArg Result.exit (all [] [fail])
    simp only [execute, List.foldl_append, List.foldl_nil, List.foldl_cons] at h
    unfold execute at normal
    simp [thenDo, normal, fail] at h
  · intro failed left right
    rw [cutoff r front left failed, cutoff r front right failed]

-- A send evaluates its receiver and ordinary positional arguments
-- before dispatch. The continuation represents the remaining arguments.
inductive Plan where
  | value (id : Nat)
  | send (receiver args : Plan) (id : Nat)
  | cons (arg rest : Plan)
  | empty

def eval (steps : Nat → Action) : Plan → Result → Result
  | .empty, r => r
  | .value i, r => thenDo r (steps i)
  | .cons a rest, r => eval steps rest (eval steps a r)
  | .send recv args i, r => thenDo (eval steps args (eval steps recv r)) (steps i)

def order : Plan → List Nat
  | .empty => []
  | .value i => [i]
  | .cons a rest => order a ++ order rest
  | .send recv args i => order recv ++ order args ++ [i]

theorem flatten (steps : Nat → Action) (p : Plan) (r : Result) :
    eval steps p r = execute r ((order p).map steps) := by
  induction p generalizing r <;>
    simp_all [eval, order, execute, List.foldl_append]

#print axioms flatten
#print axioms cutoff
#print axioms exact
end Sigfactory.ArgumentPrefix
