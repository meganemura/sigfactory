import PredicateRecheck
namespace Sigfactory.PredicateReads
open PredicateRecheck PredicateTree

-- A later lookup can depend on any previous answer. No ambient reads.
inductive Program where
  | stop
  | result (b : Bool)
  | read (key : Nat) (next : Nat → Program)

abbrev Store := Nat → Option Nat

def run (s : Store) : Program → Option (Bool × List Nat)
  | .stop => none
  | .result b => some (b, [])
  | .read k next => do
    let v ← s k
    let (b, keys) ← run s (next v)
    return (b, k :: keys)

theorem stable (s t : Store) (p : Program) (b keys)
    (old : run s p = some (b, keys))
    (same : ∀ k ∈ keys, t k = s k) : run t p = some (b, keys) := by
  induction p generalizing keys with
  | stop => simp [run] at old
  | result v => exact old
  | read k next ih =>
    cases a : s k with
    | none => simp [run, a] at old
    | some v =>
      cases h : run s (next v) with
      | none => simp [run, a, h] at old
      | some pair =>
        obtain ⟨c, ks⟩ := pair
        simp [run, a, h] at old
        obtain ⟨rfl, rfl⟩ := old
        have recRun := ih v ks h (fun j hj => same j (by simp [hj]))
        simp [run, same k (by simp), a, recRun]

def required (s : Store) (p : Nat → Program) : Inventory :=
  fun i => (run s (p i)).map Prod.snd

def decisions (s : Store) (p : Nat → Program) :=
  fun i => (run s (p i)).map Prod.fst

def check (s t : Store) : Checks := fun k => some (t k == s k)

theorem soundReplay (s t : Store) (p : Nat → Program) (tree b xs)
    (old : decideTree (decisions s p) tree = some (b, xs))
    (ok : (replay (decisions s p) tree (required s p) (check s t)).isSome = true) :
    decideTree (decisions t p) tree = some (b, xs) := by
  apply PredicateRecheck.sound _ _ _ _ _ _ _ old _ ok
  intro i keys inventory passed
  cases h : run s (p i) with
  | none => simp [required, h] at inventory
  | some pair =>
    obtain ⟨v, ks⟩ := pair
    simp [required, h] at inventory
    subst keys
    have eq := stable s t _ v ks h (by simpa [check] using passed)
    simp [decisions, h, eq]

#print axioms stable
#print axioms soundReplay
end Sigfactory.PredicateReads
