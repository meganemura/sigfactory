import JobReceiver

namespace JobUpdate
open JobReceiver StringifyDelta

-- Outer none means delivery failed. Inner none means a delivered nil.
def observe (sent : JobReceiver.Record) (lookup : Ref → Option JobReceiver.Record)
    (f : Text → Text) := (restore lookup (serialize sent)).map fun r => f r.content

theorem sameExecution (sent : JobReceiver.Record) (lookup : Ref → Option JobReceiver.Record) :
    observe sent lookup stringify ≠ observe sent lookup id ↔
    ∃ r, restore lookup (serialize sent) = some r ∧ r.content = none := by
  unfold observe
  cases h : restore lookup (serialize sent) with
  | none => simp
  | some r => cases hc : r.content <;> simp [hc, stringify]

theorem fallbackStable (sent : JobReceiver.Record) (lookup : Ref → Option JobReceiver.Record) :
    observe sent lookup stringify =
    observe sent lookup (fun x => x.orElse (fun _ => some "")) := by
  unfold observe
  cases restore lookup (serialize sent) <;> simp [fallback]

-- Two executions may load different versions of the same record.
theorem differentExecutions (sent a b : JobReceiver.Record)
    (left right : Ref → Option JobReceiver.Record)
    (ha : restore left (serialize sent) = some a)
    (hb : restore right (serialize sent) = some b) :
    observe sent left stringify = observe sent right id ↔
      b.content = some (a.content.getD "") := by
  simp [observe, ha, hb, stringify, eq_comm]

theorem nonNull (sent : JobReceiver.Record) (lookup : Ref → Option JobReceiver.Record)
    (valid : ∀ r, restore lookup (serialize sent) = some r → r.content ≠ none) :
    observe sent lookup stringify = observe sent lookup id := by
  apply Classical.byContradiction
  intro h
  obtain ⟨r, ok, hn⟩ := (sameExecution sent lookup).mp h
  exact valid r ok hn

#print axioms sameExecution
#print axioms fallbackStable
#print axioms differentExecutions
#print axioms nonNull
end JobUpdate
