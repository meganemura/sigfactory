import Evidence

namespace LiteralRead.Loads
-- None denotes an unresolved load. A leaf has a known empty list.
abbrev Edges := Nat → Option (List Nat)

def closed (edges : Edges) (ids : List Nat) : Bool :=
  ids.all fun i => match edges i with
    | none => false
    | some targets => targets.all fun j => decide (j ∈ ids)

inductive Reaches (edges : Edges) (roots : List Nat) : Nat → Prop
  | root {i} : i ∈ roots → Reaches edges roots i
  | step {i j targets} : Reaches edges roots i → edges i = some targets →
      j ∈ targets → Reaches edges roots j

theorem inside {edges : Edges} {roots ids : List Nat}
    (start : roots ⊆ ids) (checked : closed edges ids = true)
    {i} (hit : Reaches edges roots i) : i ∈ ids := by
  induction hit with
  | root h => exact start h
  | @step a b targets _ edge mem ih =>
    have ok := List.all_eq_true.mp (show ids.all _ = true from checked) a ih
    simp only [edge, List.all_eq_true] at ok
    exact of_decide_eq_true (ok b mem)

theorem safe {edges : Edges} {roots ids : List Nat}
    (start : roots ⊆ ids) (checked : closed edges ids = true)
    (tag : String) (owner : Nat) (reports : Nat → Option Report)
    (accepted : check tag owner reports ids = true)
    (es : List Edit) (path : List Nat) (fb : Option String)
    (writes : ∀ e ∈ es, ∃ i r, Reaches edges roots i ∧ reports i = some r ∧ e ∈ r.writes)
    (missing : ∀ v, fb = some v → ∃ i r, Reaches edges roots i ∧ reports i = some r ∧ v ∈ r.fallbacks)
    (t : String) (hit : readOr (run empty es) path fb = some t) : t = tag := by
  apply across_sources tag owner reports ids accepted es path fb _ _ t hit
  · intro e h
    obtain ⟨i,r,p,q,m⟩ := writes e h
    exact ⟨i,inside start checked p,r,q,m⟩
  · intro v h
    obtain ⟨i,r,p,q,m⟩ := missing v h
    exact ⟨i,inside start checked p,r,q,m⟩

#guard closed (fun _ => some []) [0]
#guard !closed (fun _ => none) [0]
#guard !closed (fun _ => some [1]) [0]
#guard closed (fun i => some [1-i]) [0,1]
#print axioms safe
end LiteralRead.Loads
