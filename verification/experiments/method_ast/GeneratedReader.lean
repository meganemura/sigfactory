import PartialLookup
import Columns
import MethodInput

namespace GeneratedReader
open Columns Lookup

-- The definition identifier is scoped to the requested owner and field.
-- A plain reader on an unchanged, loaded field decodes that row's cell.
inductive State where
  | loaded (cell : Cell)
  | unsaved
  | dirty

def decode (v : MethodInput.Values) : Cell → Nat
  | .null => v.nilRef
  | .varchar s => v.string s
  | .integer n => v.int n

def output (d : Decl) : MethodInput.Kind :=
  ⟨d.kind == .string, d.kind == .integer, d.nullArg.getD true, false⟩

def invoke (v : MethodInput.Values) (chain : List Slot) (reader : Nat)
    (state : State) (other : Nat) :=
  match resolve chain, state with
  | some id, .loaded cell => if id = reader then decode v cell else other
  | _, _ => other

theorem typed (v : MethodInput.Values) (d : Decl) (cell : Cell)
    (ok : conforms (compile d) cell) : v.has (output d) (decode v cell) := by
  have h := (schema d cell).mpr ok
  obtain ⟨k, flag⟩ := d
  have nilTag := (v.nilTag v.nilRef).mpr rfl
  cases cell <;> cases k <;> cases flag <;>
    simp_all [Columns.accepts, MethodInput.Values.has, MethodInput.Kind.allows, decode,
      output, v.stringTag, v.intTag] <;> grind

theorem checked (reader : Nat) (d : Decl) (partialChain : List (Option Slot))
    (hit : PartialLookup.winner partialChain = some reader)
    (chain : List Slot) (fit : PartialLookup.Fits partialChain chain)
    (v : MethodInput.Values) (other : Nat) (rows : List Row) (key : Option Nat)
    (row : Row) (found : select rows key = some row)
    (valid : ∀ r ∈ rows, conforms (compile d) r.value) :
    v.has (output d) (invoke v chain reader (.loaded row.value) other) := by
  have selectedRow := (selected found).1
  have resolved := PartialLookup.sound fit hit
  simpa [invoke, resolved] using typed v d row.value (valid row selectedRow)

-- Neither assignment after load nor an override is constrained by the DB.
example (v : MethodInput.Values) (id : Nat) :
    invoke v [.body id] id .unsaved v.nilRef = v.nilRef := rfl
example (v : MethodInput.Values) (cell : Cell) (x : Nat) :
    invoke v [.body 2, .body 1] 1 (.loaded cell) x = x := rfl
#print axioms checked
end GeneratedReader
