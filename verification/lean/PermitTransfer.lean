import ParametersMerge
import StrongParameters
import ArgumentBinding

namespace Sigfactory.PermitTransfer
open ParametersMerge StrongParameters ArgumentBinding

-- parent k is supplied only for a Rails multiparameter suffix.
def permit (filters : List Nat) (parent : Nat → Option Nat)
    (kind : Nat → Input) (token : Nat → Nat) : Params :=
  ⟨fun k => if (filters.contains k || (parent k).any filters.contains) &&
                permittedScalar (kind k) then some (token k) else none, true⟩

def call (args : List Params) (key id : Nat) : Option Params :=
  match args with
  | [p] => some (merge p key id)
  | _ => none

theorem transfer (filters parent kind token key id k) :
    Binds [.req] ⟨1, []⟩ ∧
    ∃ out, call [permit filters parent kind token] key id = some out ∧
      out.permitted = true ∧
      read out k = (if canonical k = key then some (id + 1)
                    else read (permit filters parent kind token) k) := by
  refine ⟨(takes_iff_binds ..).mp (by decide), merge (permit filters parent kind token) key id,
    rfl, rfl, (observation ..).1⟩

theorem retained (filters parent kind token k) :
    (permit filters parent kind token).fields k = some (token k) ↔
      (k ∈ filters ∨ ∃ p, parent k = some p ∧ p ∈ filters) ∧
      permittedScalar (kind k) = true := by
  cases e : parent k <;> simp [permit, e]

#print axioms transfer
#print axioms retained
end Sigfactory.PermitTransfer
