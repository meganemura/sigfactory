import NewBinding
namespace Sigfactory.BooleanEntry
open NewBinding

-- Outer none denotes omission. Inner none represents any non-boolean.
abbrev Payload := Option (Option Bool)

def bind (defaultValue : Bool) (p : Payload) := p.getD (some defaultValue)

inductive Hop where
  | preserve
  | omit
  | supply (v : Option Bool)

def pass : Hop → Payload → Payload
  | .preserve, p => p
  | .omit, _ => none
  | .supply v, _ => some v

def run (p : Payload) (xs : List Hop) :=
  xs.foldl (fun q h => pass h q) p

def safe (p : Payload) := p != some none

theorem transfer (p xs) : safe (run p xs) =
    xs.foldl (fun b h => match h with
      | .preserve => b
      | .omit => true
      | .supply v => v.isSome) (safe p) := by
  induction xs generalizing p with
  | nil => rfl
  | cons h xs ih =>
    change safe (run (pass h p) xs) = _
    rw [ih]
    cases h with
    | supply v => cases v <;> rfl
    | _ => rfl

theorem exactEntry (d : Bool) (p : Payload) :
    (bind d p).isSome = safe p := by
  cases p with
  | none => rfl
  | some v => cases v <;> rfl

theorem direct (key : String) (d : Bool) :
    Binds ⟨0,0,false,0⟩ (.named [] [key] false) 0 [] ∧
    bind d (run none []) = some d := by
  exact ⟨(exact_shape _ _ _ _).mp rfl, rfl⟩

example : bind true (run none [.supply none]) = none := rfl
#print axioms direct
#print axioms transfer
#print axioms exactEntry
end Sigfactory.BooleanEntry
