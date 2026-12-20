import Lookup
import Incremental

namespace Dispatch
open Incremental Lookup

-- The saved input is the ordered prefix through the reviewed body.
-- Rebuild that prefix on every guard check, even when the chain shrinks.
def input (chain : List Slot) (i : Nat) (_ : Unit) := chain.take (i+1)

def query : Check Unit (List Slot) (Option Nat) :=
  .read () fun slots => .done (resolve slots)

def reusable (old fresh : List Slot) (i : Nat) :=
  agrees (input fresh i) (run (input old i) query).reads

theorem guard (old fresh : List Slot) (i : Nat) :
    reusable old fresh i = true ↔ fresh.take (i+1) = old.take (i+1) := by
  simp only [reusable, agrees_iff, input, run, query]
  simp

theorem preserved {old fresh : List Slot} {i id : Nat}
    (reviewed : accepts old i id = true) (hit : reusable old fresh i = true) :
    resolve fresh = some id :=
  stable reviewed ((guard old fresh i).mp hit)

theorem invalidate {old fresh : List Slot} {i id : Nat}
    (reviewed : accepts old i id = true) (changed : resolve fresh ≠ some id) :
    reusable old fresh i = false := by
  cases h : reusable old fresh i with
  | false => rfl
  | true => exact False.elim (changed (preserved reviewed h))

-- On a miss resolve the whole new chain. A removed winner can expose
-- another definition beyond the end of the previously observed prefix.
def update (old fresh : List Slot) (i id : Nat) :=
  if reusable old fresh i then some id else resolve fresh

theorem update_eq {old fresh : List Slot} {i id : Nat}
    (reviewed : accepts old i id = true) :
    update old fresh i id = resolve fresh := by
  unfold update
  split
  · next hit => exact (preserved reviewed hit).symm
  · rfl

#print axioms invalidate
#print axioms update_eq
end Dispatch
