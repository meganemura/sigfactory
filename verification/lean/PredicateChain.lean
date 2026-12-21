import PredicateSuper
namespace Sigfactory.PredicateChain
open Lookup SuperResult PredicateSuper PredicateLookup PredicateReads CallerDecision

-- Erase only known misses and pure unconditional forwarding bodies.
def compact (body : Nat → Body) : List Slot → List Slot
  | [] => []
  | .miss :: xs => compact body xs
  | .body id :: xs =>
    match body id with
    | .delegate => compact body xs
    | _ => .body id :: compact body xs
  | .blocked :: xs => .blocked :: compact body xs

theorem result (body env xs) :
    SuperResult.run body env (compact body xs) = SuperResult.run body env xs := by
  induction xs with
  | nil => rfl
  | cons s xs ih =>
    cases s with
    | blocked => rfl
    | miss => exact ih
    | body id =>
      cases h : body id <;> simp [compact, SuperResult.run, h, ih]

theorem project (body env xs) :
    decision body env (compact body xs) = decision body env xs := by
  rw [projects, projects, result]

-- The original key trace may validate an intermediate chain. The
-- final chain can differ in length and placement of forwarding layers.
theorem transfer (s t : Store) (old new : Env) (body : Nat → Body) (ks b keys after)
    (before : PredicateReads.run (store s old) (program body ks) = some (b, keys))
    (same : ∀ k ∈ keys, store t new k = store s old k)
    (shape : compact body after = compact body (ks.map (slot ∘ t))) :
    decision body new after = some b := by
  rw [← project, shape, project]
  exact PredicateSuper.transfer s t old new body ks b keys before same

#print axioms result
#print axioms transfer
end Sigfactory.PredicateChain
