-- A normal-path abstraction. The classifier and the Ruby effects are external.
namespace Protocol
inductive Event where
  | request
  | preserve
  | barrier
  deriving DecidableEq

def scan : List Event → Bool
  | [] => false
  | .request :: _ => true
  | .preserve :: xs => scan xs
  | .barrier :: _ => false

-- Most recent event first. The initial state and barrier results are arbitrary.
inductive Trace : List Event → Bool → Prop where
  | initial (b) : Trace [] b
  | request {xs b} : Trace xs b → Trace (.request :: xs) true
  | preserve {xs b} : Trace xs b → Trace (.preserve :: xs) b
  | barrier {xs b} (after : Bool) : Trace xs b → Trace (.barrier :: xs) after

theorem read {xs b} (h : Trace xs b) : scan xs = true → b = true := by
  induction h with
  | initial => simp [scan]
  | request => simp
  | preserve _ ih => exact ih
  | barrier => simp [scan]

example : Trace [.preserve, .request] true ∧ scan [.preserve, .request] = true :=
  ⟨.preserve (.request (.initial false)), rfl⟩

-- A hidden reset classified as preserve defeats the proposed interpretation.
example : Trace [.barrier, .request] false ∧ scan [.preserve, .request] = true :=
  ⟨.barrier false (.request (.initial false)), rfl⟩
end Protocol
