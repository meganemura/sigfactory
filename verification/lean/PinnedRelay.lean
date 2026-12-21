import MixinFootprint
import YieldRelay

namespace Sigfactory.PinnedRelay
open DispatchEffects SelectorBound Lookup PartialLookup MixinFootprint
open YieldSource YieldOutput YieldGuard YieldRelay

-- Widen producer evidence only by checking the new contract again.
-- A retained contract can use a smaller producer set.
theorem compose (pin paths rows targets extra)
    (ok : MixinFootprint.checked pin paths rows targets = true)
    (away : separate (targets.map Target.selector) extra = true)
    (p : Path) (seen : p ∈ paths) (name : String) (hit : possible pin p name)
    (chain : List Slot)
    (fits : ∀ t ∈ targets, t.selector = name → Fits t.chain chain)
    (body : Body) (old now : List Nat) (c : Contract)
    (contract : check old (quiet body true) (some c) = true)
    (subset : now ⊆ old)
    (present : Bool) (allowed : c.required = true → present = true)
    (chunks : List (List Nat))
    (semantics : ∀ t ∈ targets, t.selector = name →
      resolve chain = some t.expected →
      ∀ xs ∈ chunks, ∀ x ∈ xs, x ∈ now) :
    safe present c (relay present body chunks) := by
  obtain ⟨_, t, ht, eq, winner⟩ := selected _ _ _ _ _ ok away p seen name hit
  have typed := semantics t ht eq (winner chain (fits t ht eq))
  exact checkedRelay body old c contract present allowed chunks
    (fun xs mem x hx => subset (typed xs mem x hx))

#print axioms compose

-- A round carries the union of possible tags per caller. This relation
-- permits a new caller only if some previous summary covers its inputs.
abbrev Round := List (List Nat)
def refines (next prior : Round) :=
  ∀ row ∈ next, ∃ prev ∈ prior, row ⊆ prev

inductive Rounds (initial : Round) : Round → Prop where
  | start : Rounds initial initial
  | step {prior next} : Rounds initial prior → refines next prior → Rounds initial next

theorem stableInputs (initial current : Round) (h : Rounds initial current) :
    current.flatten ⊆ initial.flatten := by
  induction h with
  | start => exact fun _ m => m
  | step _ sub ih =>
    intro x mem
    obtain ⟨row, seen, hx⟩ := List.mem_flatten.mp mem
    obtain ⟨old, ho, incl⟩ := sub row seen
    exact ih (List.mem_flatten.mpr ⟨old, ho, incl hx⟩)

-- The producer check can stay green while an uncovered call violates it.
#guard check [1] false (some ⟨true, [1]⟩)
example : ¬ safe true ⟨true, [1]⟩ (relay true .emit [[2]]) := by
  simp [YieldOutput.safe, relay, attempts]

#print axioms stableInputs
end Sigfactory.PinnedRelay
