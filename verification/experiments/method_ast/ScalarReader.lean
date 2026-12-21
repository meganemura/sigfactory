import GeneratedReader

namespace ScalarReader
open Columns Lookup

-- Logical projection after adapter normalization. An integer here is
-- either a finite timestamp in ticks or a normalized 0/1 boolean.
inductive Kind where
  | datetime | boolean
  deriving DecidableEq

inductive Value where
  | null | time (ticks : Int) | zoned (ticks : Int) | flag (b : Bool)
  deriving DecidableEq

def valid (kind : Kind) (nullable : Bool) : Cell → Prop
  | .null => nullable = true
  | .integer n => kind = .datetime ∨ n = 0 ∨ n = 1
  | .varchar _ => False

def decode (kind : Kind) (aware : Bool) : Cell → Option Value
  | .null => some .null
  | .varchar _ => none
  | .integer n =>
    match kind with
    | .datetime => some (if aware then .zoned n else .time n)
    | .boolean => if n = 0 then some (.flag false)
                  else if n = 1 then some (.flag true) else none

def allowed (kind : Kind) (nullable : Bool) : Value → Prop
  | .null => nullable = true
  | .flag _ => kind = .boolean
  | .time _ | .zoned _ => kind = .datetime

def invoke (chain : List Slot) (reader : Nat) (kind : Kind) (aware : Bool)
    (state : GeneratedReader.State) (other : Option Value) :=
  match resolve chain, state with
  | some id, .loaded cell => if id = reader then decode kind aware cell else other
  | _, _ => other

theorem typed (kind : Kind) (nullable aware : Bool) (cell : Cell)
    (ok : valid kind nullable cell) :
    ∃ x, decode kind aware cell = some x ∧ allowed kind nullable x ∧
      (x = .null ↔ cell = .null) := by
  cases cell with
  | null => exact ⟨.null, rfl, ok, by simp⟩
  | varchar => contradiction
  | integer n =>
    cases kind with
    | datetime => cases aware <;> simp [decode, allowed]
    | boolean =>
      simp [valid] at ok
      rcases ok with rfl | rfl <;> simp [decode, allowed]

theorem checked (kind : Kind) (nullable : Bool) (reader : Nat)
    (evidence : List (Option Slot)) (hit : PartialLookup.winner evidence = some reader)
    (chain : List Slot) (fit : PartialLookup.Fits evidence chain)
    (aware : Bool) (other : Option Value) (rows : List Row) (key : Option Nat)
    (row : Row) (found : select rows key = some row)
    (validRows : ∀ r ∈ rows, valid kind nullable r.value) :
    ∃ x, invoke chain reader kind aware (.loaded row.value) other = some x ∧
      allowed kind nullable x ∧ (x = .null ↔ row.value = .null) := by
  have resolved := PartialLookup.sound fit hit
  simpa [invoke, resolved] using typed kind nullable aware row.value
    (validRows row (selected found).1)

example : decode .boolean false (.integer 2) = none := by decide
example : decode .datetime false (.integer 0) ≠ decode .datetime true (.integer 0) := by decide
#print axioms checked
end ScalarReader
