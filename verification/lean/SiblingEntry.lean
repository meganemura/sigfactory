import KeywordTransfer
namespace Sigfactory.SiblingEntry
open KeywordFields

-- Plain symbol-keyed arguments before binding. Unknown values may vary
-- independently or together. A known token describes the actual argument.
abbrev Packet := List (Nat × Option Nat)

def select (key : Nat) (p : Packet) :=
  (p.filter (fun kv => kv.1 == key)).map Prod.snd

-- Concrete supplied values, in source order. Unknown entries can hold any value.
def realize (p : Packet) (values : Nat → Nat) :=
  p.map (fun kv => (kv.1, kv.2.getD (values kv.1)))

theorem literal (key x : Nat) (p : Packet) (values : Nat → Nat)
    (unique : select key p = [some x]) :
    (realize p values).lookup key = some x := by
  induction p with
  | nil => simp [select] at unique
  | cons head tail ih =>
    rcases head with ⟨k, hint⟩
    by_cases h : k = key
    · simp [select, h] at unique
      simp [realize, h, unique.1]
    · have rest : select key tail = [some x] := by simpa [select, h] using unique
      simpa [List.lookup, realize, beq_eq_false_iff_ne.mpr (Ne.symm h)] using ih rest

theorem entry (calls : List Call) (key : Nat) (tag : Nat → Nat) (kind : Nat)
    (seen : calls ≠ [])
    (cover : ∀ c ∈ calls, ∃ p x values, select key p = [some x] ∧
      get c key = (realize p values).lookup key ∧ tag x = kind) :
    ∃ tags, infer calls key tag = some tags ∧ tags ⊆ [kind] := by
  apply (principal ..).mpr
  refine ⟨seen, fun c hc => ?_⟩
  obtain ⟨p, x, values, h, ok, t⟩ := cover c hc
  exact ⟨x, ok.trans (literal key x p values h), by simp [t]⟩

#print axioms literal
#print axioms entry
end Sigfactory.SiblingEntry
