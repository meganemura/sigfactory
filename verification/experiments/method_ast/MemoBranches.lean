import MemoObservations

namespace MemoBranches
open MemoIdentity MemoMutation

inductive Program where
  | done
  | store (w : Write) (next : Program)
  | test (site : Nat) (x : Read) (p : Nat → Bool) (yes no : Program)

abbrev Decision := Nat × Bool
abbrev Split := Nat × Bool × Bool

def trace (s : Side) (h : Heap) : Program → List Decision
  | .done => []
  | .store w next => trace s (execute s h [w]) next
  | .test i x p yes no =>
    let b := p (h (s x))
    (i,b) :: (if b then trace s h yes else trace s h no)

-- Stop at the first differing decision, even if both arms later rejoin.
def first (a b : Heap) : Program → Option Split
  | .done => none
  | .store w next => first (execute Read.before a [w]) (execute Read.afterEdit b [w]) next
  | .test i x p yes no =>
    let l := p (a x.before)
    let r := p (b x.afterEdit)
    if l = r then (if l then first a b yes else first a b no)
    else some (i,l,r)

theorem aligned (prog : Program) (a b : Heap) :
    first a b prog = none ↔ trace Read.before a prog = trace Read.afterEdit b prog := by
  induction prog generalizing a b with
  | done => simp [first, trace]
  | store w next ih => exact ih _ _
  | test i x p yes no iy ino =>
    cases l : p (a x.before) <;> cases r : p (b x.afterEdit) <;>
      simp [first, trace, l, r, iy, ino]

theorem earliest (prog : Program) (a b : Heap) (i : Nat) (l r : Bool)
    (hit : first a b prog = some (i,l,r)) :
    l ≠ r ∧ ∃ common left right,
      trace Read.before a prog = common ++ (i,l) :: left ∧
      trace Read.afterEdit b prog = common ++ (i,r) :: right := by
  induction prog generalizing a b with
  | done => contradiction
  | store w next ih => exact ih _ _ hit
  | test j x p yes no iy ino =>
    cases u : p (a x.before) <;> cases v : p (b x.afterEdit) <;>
      simp [first, u, v] at hit <;> simp only [trace, u, v, Bool.false_eq_true, ite_false, ite_true]
    · obtain ⟨ne, c, s, t, hs, ht⟩ := ino a b hit
      exact ⟨ne, (j,false)::c, s, t, by simp [hs], by simp [ht]⟩
    · obtain ⟨rfl,rfl,rfl⟩ := hit
      exact ⟨by decide, [], _, _, rfl, rfl⟩
    · obtain ⟨rfl,rfl,rfl⟩ := hit
      exact ⟨by decide, [], _, _, rfl, rfl⟩
    · obtain ⟨ne, c, s, t, hs, ht⟩ := iy a b hit
      exact ⟨ne, (j,true)::c, s, t, by simp [hs], by simp [ht]⟩

#print axioms aligned
#print axioms earliest
end MemoBranches
