import YieldBranch
namespace Sigfactory.YieldSplit
open YieldSource YieldOutput YieldBranch

-- Each producer invocation binds a fresh slot. After a framed test,
-- the then arm can assign any tag and exit, the else arm yields directly.
structure Visit where
  input : Nat
  matched : Bool
  assigned : Nat

def lower (v : Visit) : Bool × Site Nat :=
  (!v.matched, ⟨v.input, fun _ => if v.matched then v.assigned else v.input⟩)

def emitted (vs : List Visit) :=
  forward 0 (sites false true (vs.map lower))

theorem inputs (vs : List Visit) (producer : List Nat) (c : Contract)
    (ok : check producer false (some { c with required := true }) = true)
    (typed : ∀ v ∈ vs, v.input ∈ producer) :
    ∀ x ∈ emitted vs, x ∈ c.tags := by
  apply checkedBranch producer {c with required := true} false true ok
    (fun _ => rfl) 0 (vs.map lower)
  · intro v m
    obtain ⟨a,h,rfl⟩ := List.mem_map.mp m
    exact typed a h
  · intro v m take
    obtain ⟨a,_,rfl⟩ := List.mem_map.mp m
    simp [lower] at take
    simp [lower, take]

theorem absent (vs : List Visit) (c : Contract) :
    safe false c (emitted vs) ↔ ∀ v ∈ vs, v.matched = true := by
  induction vs with
  | nil => simp [safe, emitted, forward, sites]
  | cons a rest ih =>
    cases h : a.matched <;> simp [safe, emitted, forward, sites, lower, h] at ih ⊢

#print axioms inputs
#print axioms absent
end Sigfactory.YieldSplit
