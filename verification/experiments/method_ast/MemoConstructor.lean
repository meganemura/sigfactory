import MemoResult

namespace MemoConstructor
open MemoResult Truthiness

-- Normal completion of standard Class#new. IDs abstract object identity.
def memo (m id : Nat) (old : Value) := orElse old (fun _ => .record m id)

theorem result (m id : Nat) (old : Value)
    (prior : old = .nil ∨ tag old ∈ [Arm.named m]) :
    tag (memo m id old) = .named m := by
  have h := sound [.named m] [.named m] [.named m] (by simp [MemoResult.accepts, kept])
    old (fun _ => .record m id) prior (by simp [tag])
  simpa [memo] using h

-- Repeated completed calls are the only writes in this history.
def history (m : Nat) : List Nat → Value
  | [] => .nil
  | id :: past => memo m id (history m past)

theorem emitted (m written output : Nat) (same : written = m ∧ output = written)
    (past : List Nat) (id : Nat) :
    tag (memo m id (history m past)) = .named output := by
  obtain ⟨rfl, rfl⟩ := same
  induction past generalizing id with
  | nil => exact result _ _ _ (.inl rfl)
  | cons n xs ih => exact result _ _ _ (.inr (List.mem_singleton.mpr (ih n)))

-- A replacement that skips the write may change the next read.
theorem nextRead (m id : Nat) (old : Value) :
    memo m id old = old ↔ truth old = true := by
  cases old <;> simp [memo, orElse, truth]

#print axioms emitted
#print axioms nextRead
end MemoConstructor
