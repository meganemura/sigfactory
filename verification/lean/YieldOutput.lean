import YieldSource

namespace Sigfactory.YieldOutput
open YieldSource

-- One ordinary argument, atomic alternatives, no block result claim.
structure Contract where
  required : Bool
  tags : List Nat

def check (producer : List Nat) (noYieldWhenAbsent : Bool) : Option Contract → Bool
  | none => false
  | some c => (c.required || noYieldWhenAbsent) && !producer.isEmpty &&
      producer.all (c.tags.contains ·)

-- No block is safe with respect to a missing-block yield exactly when
-- the trace never reaches a yield. Other exceptions are outside scope.
def safe (present : Bool) (c : Contract) (trace : List Nat) : Prop :=
  if present then ∀ x ∈ trace, x ∈ c.tags else trace = []

theorem checked (producer : List Nat) (absent : Bool) (c : Contract)
    (ok : check producer absent (some c) = true)
    (present : Bool) (allowed : c.required = true → present = true)
    (slot : Nat) (sites : List (Site Nat))
    (origin : ∀ s ∈ sites, s.incoming ∈ producer)
    (stable : ∀ s ∈ sites, s.bindingAtYield slot = s.incoming)
    (guarded : absent = true → present = false → sites = []) :
    safe present c (forward slot sites) := by
  simp only [check, Bool.and_eq_true, Bool.or_eq_true, List.all_eq_true, List.contains_iff_mem] at ok
  cases present with
  | true =>
    exact wrapper_safe (· ∈ c.tags) producer slot sites ok.2 origin stable
  | false =>
    have h := guarded (ok.1.1.resolve_left (by intro req; cases allowed req)) rfl
    simp [safe, forward, h]

theorem optional_counterexample (tags : List Nat) (x : Nat) (xs : List Nat) :
    ¬ safe false ⟨false, tags⟩ (x :: xs) := by simp [safe]

#print axioms checked
#print axioms optional_counterexample
end Sigfactory.YieldOutput
