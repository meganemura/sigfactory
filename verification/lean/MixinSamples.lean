import OccurrenceAgreement

namespace Sigfactory.MixinSamples
open OccurrenceAgreement

-- Site ID binds path, byte span, operation and argument ordinal.
-- Run ID binds process and load epoch. Object IDs are local to that run.
structure Key where
  revision : Nat
  run : Nat
  site : Nat
  deriving DecidableEq

abbrev Pair := Nat × Nat
structure Sample where
  key : Key
  index : Nat
  observed : Option Pair

def value (k : Key) (s : Sample) :=
  if s.key = k then s.observed else none

-- Expected count comes from an independently closed site log.
def check (k : Key) (count : Nat) (target : Pair) (xs : List Sample) :=
  decide (xs.map Sample.index = List.range count) &&
  decide (agree (xs.map (value k)) = some target)

theorem exactLog (k count target xs) :
    check k count target xs = true ↔
      xs.map Sample.index = List.range count ∧ xs ≠ [] ∧
      ∀ s ∈ xs, s.key = k ∧ s.observed = some target := by
  simp only [check, Bool.and_eq_true, decide_eq_true_eq, OccurrenceAgreement.exact,
    List.forall_mem_map]
  simp [value]

theorem covered {k count target xs} (ok : check k count target xs = true)
    (actual : Nat → Pair)
    (faithful : ∀ s ∈ xs, s.observed = some (actual s.index)) :
    ∀ i < count, actual i = target := by
  obtain ⟨indices, _, uniform⟩ := (exactLog ..).mp ok
  intro i hi
  have mem : i ∈ xs.map Sample.index := by rw [indices]; exact List.mem_range.mpr hi
  obtain ⟨s, hs, rfl⟩ := List.mem_map.mp mem
  exact Option.some.inj ((faithful s hs).symm.trans (uniform s hs).2)

#print axioms covered
end Sigfactory.MixinSamples
