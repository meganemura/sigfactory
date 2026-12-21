import PrimitiveSend

namespace Sigfactory.SelectorRelay
open PrimitiveSend NewBinding

-- Starting after the outer selector, each pinned send consumes one more.
inductive Relay : List Nat → List Nat → Prop where
  | target (xs) : Relay xs xs
  | send {xs ys} (selector : Nat) : Relay xs ys → Relay (selector :: xs) ys

theorem suffix {xs ys} (h : Relay xs ys) : ∃ pre, xs = pre ++ ys := by
  induction h with
  | target => exact ⟨[], rfl⟩
  | send selector _ ih =>
    obtain ⟨p, rfl⟩ := ih
    exact ⟨selector :: p, rfl⟩

theorem zero {ys} (h : Relay [] ys) (s : Shape) (k : Keywords)
    (entered : Binds s k ys.length []) :
    keep [.primitive] (.direct 0 []) s k = true := by
  cases h
  exact sound _ _ _ _ .primitive [] [] (by simp) ⟨rfl, rfl⟩ entered

-- A one-argument target is reachable despite a two-element outer tail.
example : Relay [0,1] [1] ∧ Binds ⟨1,0,false,0⟩ .hash 1 [] ∧
    keep [.primitive] (.direct 0 [0,1]) ⟨1,0,false,0⟩ .hash = false := by
  exact ⟨.send 0 (.target _), (exact_shape _ _ _ _).mp (by decide), by decide⟩

-- A captured Method may later receive any arguments.
theorem escaped (selector : Nat) (s : Shape) (k : Keywords) :
    keep [.unknown] (.direct selector []) s k = true := by
  simp [PrimitiveSend.keep, count]

#print axioms suffix
#print axioms zero
#print axioms escaped
end Sigfactory.SelectorRelay
