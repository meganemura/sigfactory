import RecordRead

namespace Sigfactory.RecordEdge
open ReceiverTransfer RecordRead RecordMerge

-- Each slot names a required implementation or configuration token.
abbrev Evidence := List (Option Nat)
def matchesAll (required : List Nat) (actual : Evidence) :=
  decide (actual = required.map some)

abbrev Edges := List (Nat × Nat)
def edge (es : Edges) (x y : Nat) := (x,y) ∈ es

def check (ok : Nat → Bool) (es : Edges) :=
  es.all fun e => !ok e.1 || ok e.2

theorem exact (ok : Nat → Bool) (es : Edges) :
    check ok es = true ↔ Safe (fun i => ok i = true) (edge es) := by
  simp only [check, List.all_eq_true, Safe, edge]
  constructor
  · intro h x y hx hxy
    simpa [hx] using h (x,y) hxy
  · rintro h ⟨x,y⟩ hxy
    cases hx : ok x with
    | false => simp
    | true => simp [h x y hx hxy]

theorem checked (req : List Nat) (facts : Nat → Evidence) (first second : Edges)
    (left : check (fun i => matchesAll req (facts i)) first = true)
    (right : check (fun i => matchesAll req (facts i)) second = true)
    (env : Nat → Nat → Cell) (observe : Nat → Cell) (k s)
    (contract : ∀ i, facts i = req.map some → observe i = choose (env i k) (patch (env i) s))
    (x y : Nat) (start : matchesAll req (facts x) = true)
    (path : chain (edge first) (edge second) x y)
    (same : reads (env x) (env y) s) (base : valid s ∨ env x k = env y k) :
    facts y = req.map some ∧ observe x = observe y := by
  have h := propagate (fun i => matchesAll req (facts i) = true) _ _
    ((exact ..).mp left) ((exact ..).mp right) env observe k s
    (fun i hi => contract i (of_decide_eq_true hi)) x y start path same base
  exact ⟨of_decide_eq_true h.1, h.2⟩

#print axioms checked
end Sigfactory.RecordEdge
