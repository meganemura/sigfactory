import MemoWrites

namespace MemoOptional
open MemoWrites MemoConstructor MemoResult Truthiness

-- The outer option denotes omission. A supplied Ruby nil is some .nil.
def bind (arg : Option Value) := arg.getD .nil

-- None means that the fallback did not return normally.
def evaluate (m : Nat) (old : Value) (arg : Option Value)
    (construct : Value → Option Nat) : Option Value :=
  if truth old then some old else (construct (bind arg)).map (Value.record m)

theorem normal (m written output : Nat) (same : written = m ∧ output = written)
    (sites : List Write) (ok : closed sites = true)
    (old : Value) (prior : Reach m sites old)
    (arg : Option Value) (construct : Value → Option Nat) (v : Value)
    (returned : evaluate m old arg construct = some v) : tag v = .named output := by
  obtain ⟨rfl, rfl⟩ := same
  cases h : truth old with
  | true =>
    simp [evaluate, h] at returned
    subst v
    simpa [memo, orElse, h] using safe ok prior 0
  | false =>
    cases e : construct (bind arg) with
    | none => simp [evaluate, h, e] at returned
    | some id =>
      simp [evaluate, h, e] at returned
      subst v
      rfl

theorem omitted (m old f) :
    evaluate m old none f = evaluate m old (some .nil) f := rfl

theorem cached (m id arg f) :
    evaluate m (.record m id) arg f = some (.record m id) := rfl

example : bind (some .falseValue) ≠ bind none := by decide
#print axioms normal
end MemoOptional
