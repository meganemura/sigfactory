/- What `add_data` of a plot gives, for every graph and every set.

   The graph keeps a list of its sets. `add_data` makes the list where
   there is none, comes back with nil where the new set has no points, and
   else puts the set at the end and gives the list. -/
namespace Sigfactory.GraphData

variable {S : Type}

/-- `@data`: nil before anything wrote it, else a list. The result and the
    variable after the call. -/
def add (held : Option (List S)) (set : S) (empty : Bool) : Option (List S) × Option (List S) :=
  let sets := held.getD []
  if empty then (none, some sets) else (some (sets ++ [set]), some (sets ++ [set]))

/-- What it gives is the list the graph keeps, or nil. -/
theorem it_gives_the_kept_list (held : Option (List S)) (set : S) (empty : Bool) :
    (add held set empty).1 = none ∨ (add held set empty).1 = (add held set empty).2 := by
  cases empty <;> simp [add]

/-- It gives nil only for a set with no points. -/
theorem nil_only_for_an_empty_set (held : Option (List S)) (set : S) (empty : Bool) :
    (add held set empty).1 = none ↔ empty = true := by
  cases empty <;> simp [add]

/-- The four calls of the conformance: two sets, an empty one, and one
    after `clear_data`. -/
def sizes : List (Option Nat) :=
  let first := add (some []) () false
  let second := add first.2 () false
  let third := add second.2 () true
  let last := add (some []) () false
  [first.1, second.1, third.1, last.1].map (Option.map List.length)

def agrees (plot series : List (Option Nat)) : Bool := plot == sizes && series == sizes

theorem agrees_sound (plot series : List (Option Nat)) (h : agrees plot series = true) : plot = sizes ∧ series = sizes := by
  simp only [agrees, Bool.and_eq_true, beq_iff_eq] at h
  exact h

end Sigfactory.GraphData
