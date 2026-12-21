import ResourceProjection

namespace RouteSnapshot
open RouteCapture ResourceProjection

-- Both tables use the same interning of action and route identities.
abbrev Table := List (Nat × List (Nat × Shape))

def families (t : Table) := t.map fun x => x.2.map Prod.snd

def reuse (source : Table) : Option Table → Bool
  | none => false
  | some live => decide (source = live) && covers (families source)

theorem checked (source : Table) (live : Option Table) :
    reuse source live = true ↔
      ∃ t, live = some t ∧ source = t ∧ families t ≠ [] ∧
        ∀ paths ∈ families t, paths ≠ [] ∧ ∀ p ∈ paths, ∀ q b,
          CallbackRoot.initialized [step (param p q b)] = true := by
  cases live with
  | none => simp [reuse]
  | some t =>
    by_cases h : source = t
    · subst t
      simp [reuse, criterion]
    · simp [reuse, h]

#print axioms checked
end RouteSnapshot
