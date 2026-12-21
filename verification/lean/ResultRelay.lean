import ResultContext
import Lookup

namespace Sigfactory.ResultRelay
open Sigfactory.ResultContext

-- A successful call starts with the already evaluated value inside the
-- callee. Only the method result enters the caller, even after early return.
def observe (chain : List Lookup.Slot) (body : Nat → α)
    (inside outside : List Frame) (inner outer : Nat → Exit α) : Option α :=
  (Lookup.resolve chain).map fun id =>
    let result := value (run inner 0 (.normal (body id)) inside)
    value (run outer 0 (.normal result) outside)

theorem relay (before after : List Lookup.Slot) (a b : Nat → α)
    (i j old new : Nat) (ha : Lookup.accepts before i old = true)
    (hb : Lookup.accepts after j new = true)
    (inside outside : List Frame) (inner outer : Nat → Exit α) :
    observe before a inside outside inner outer = observe after b inside outside inner outer ↔
    carries outside = false ∨ carries inside = false ∨ a old = b new := by
  unfold observe
  rw [Lookup.sound ha, Lookup.sound hb]
  simp only [Option.map_some, Option.some.injEq, transport]

#print axioms relay
end Sigfactory.ResultRelay
