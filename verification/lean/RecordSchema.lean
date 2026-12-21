import RecordEdge

namespace Sigfactory.RecordSchema
open RecordRead RecordMerge

inductive Need where
  | merge | fetch | lookup | defaultMethod | nilDefault
  deriving DecidableEq

abbrev Facts := Need → Option Nat

-- Token 1 represents positive evidence for the trusted primitive/config.
def needs (h : Nat → Cell) : Source → List Need
  | .omit | .literal _ => []
  | .lookup k => if (h k).isSome then [.lookup] else [.lookup, .defaultMethod, .nilDefault]
  | .fetch k rest => .fetch :: (if (h k).isSome then [] else needs h rest)

def ready (f : Facts) (ns : List Need) :=
  ∀ n ∈ ns, f n = some 1

-- Outer none refuses evaluation. Inner none is an omitted patch.
def run (f : Facts) (h : Nat → Cell) : Source → Option Cell
  | .omit => some none
  | .literal v => some (some v)
  | .lookup k =>
    if f .lookup = some 1 then
      match h k with
      | some v => some (some v)
      | none => if f .defaultMethod = some 1 ∧ f .nilDefault = some 1
                then some (some 0) else none
    else none
  | .fetch k rest =>
    if f .fetch = some 1 then
      match h k with
      | some v => some (some v)
      | none => run f h rest
    else none

theorem exact (f h s) :
    run f h s = some (patch h s) ↔ ready f (needs h s) := by
  induction s with
  | «omit» | literal => simp [run, patch, needs, ready]
  | lookup k =>
    cases e : h k <;> simp [run, patch, needs, ready, e, Option.getD] <;> split <;> simp_all
  | fetch k rest ih =>
    cases e : h k <;> simp [run, patch, needs, e, Option.or, ih, show ∀ n ns,
      ready f (n :: ns) ↔ f n = some 1 ∧ ready f ns by simp [ready]]
    all_goals simp [ready] at *

def accepts (f : Facts) (h : Nat → Cell) (s : Source) :=
  let ns := Need.merge :: needs h s
  RecordEdge.matchesAll (ns.map fun _ => 1) (ns.map f)

theorem rows (f : Facts) (ns : List Need) :
    RecordEdge.matchesAll (ns.map fun _ => 1) (ns.map f) = true ↔ ready f ns := by
  induction ns with
  | nil => simp [RecordEdge.matchesAll, ready]
  | cons n ns ih =>
    simp [RecordEdge.matchesAll, ready] at *

theorem checked (f h s) :
    accepts f h s = true ↔ f .merge = some 1 ∧ run f h s = some (patch h s) := by
  rw [accepts, rows, exact]
  simp [ready]

-- Each receiver computes its own obligations, including newly taken fallbacks.
theorem transfer (s : Source) (env : Nat → Nat → Cell) (facts : Nat → Facts)
    (es : RecordEdge.Edges) (x y : Nat)
    (edges : RecordEdge.check (fun i => accepts (facts i) (env i) s) es = true)
    (start : accepts (facts x) (env x) s = true) (step : (x,y) ∈ es) :
    facts y .merge = some 1 ∧ run (facts y) (env y) s = some (patch (env y) s) :=
  (checked ..).mp ((RecordEdge.exact ..).mp edges x y start step)

#print axioms transfer
end Sigfactory.RecordSchema
