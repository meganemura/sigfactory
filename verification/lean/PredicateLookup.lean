import PredicateReads
namespace Sigfactory.PredicateLookup
open PredicateReads Lookup

-- Keys identify positions for a selector, with the order supplied externally.
-- Missing observations block reuse just like an explicit barrier.
def slot : Option Nat → Slot
  | none | some 1 => .blocked
  | some 0 => .miss
  | some (n+2) => .body n

def lookup (expected : Nat) : List Nat → Program
  | [] => .stop
  | k :: ks => .read k fun v =>
    match slot (some v) with
    | .blocked => .stop
    | .miss => lookup expected ks
    | .body n => .result (n == expected)

theorem correct (s : Store) (expected : Nat) (ks : List Nat) :
    (run s (lookup expected ks)).map Prod.fst =
      (resolve (ks.map (slot ∘ s))).map (fun n => n == expected) := by
  induction ks with
  | nil => rfl
  | cons k ks ih =>
    cases h : s k with
    | none => simp [run, lookup, h, slot, resolve]
    | some v =>
      cases hs : slot (some v) with
      | blocked => simp [run, lookup, h, hs, resolve]
      | body n => simp [run, lookup, h, hs, resolve]
      | miss =>
        cases r : run s (lookup expected ks) <;> simp [run, lookup, h, hs, r, resolve] at ih ⊢ <;> exact ih

theorem sameTarget (s t : Store) (expected : Nat) (ks reads : List Nat)
    (old : run s (lookup expected ks) = some (true, reads))
    (same : ∀ k ∈ reads, t k = s k) :
    resolve (ks.map (slot ∘ t)) = some expected := by
  have h := correct t expected ks
  rw [stable s t _ _ _ old same] at h
  cases r : resolve (ks.map (slot ∘ t)) <;> simp [r] at h ⊢
  exact h

#print axioms correct
#print axioms sameTarget
end Sigfactory.PredicateLookup
