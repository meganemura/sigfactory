import ArgumentBinding
import KeywordPacket

namespace Sigfactory.KeywordHash
open ArgumentBinding KeywordPacket

-- No positional inputs, a parent with just one required positional
-- formal, and no keyword parameters. A hash is modeled by its entries.
def pack (names : List Nat) (initial : Nat → Nat) (writes : Nat → List Nat) :=
  if takes [.req] ⟨0, names⟩ then
    some (packet names (current initial writes)).kw
  else none

theorem shape (names : List Nat) : Binds [.req] ⟨0, names⟩ ↔ names ≠ [] := by
  rw [← takes_iff_binds]
  cases names <;> simp [takes, keyed, hasNokey, Param.isKeyed, countReq, countOpt,
    hasRest, hasKeyrest, requiredKeys, Param.required]

theorem packed (names : List Nat) (initial : Nat → Nat) (writes : Nat → List Nat) :
    (pack names initial writes).isSome = true ↔ names ≠ [] := by
  rw [← shape, ← takes_iff_binds]
  unfold pack
  split <;> simp_all

theorem lookup (names : List Nat) (initial : Nat → Nat) (writes : Nat → List Nat)
    (k : Nat) :
    (pack names initial writes).bind (fun entries => entries.lookup k) =
    if k ∈ names then some (Rebind.finalValue (initial k) (writes k)) else none := by
  unfold pack
  split
  · simp [packet, KeywordPacket.find, current]
  · rename_i h
    rw [takes_iff_binds, shape] at h
    simp_all

#print axioms shape
#print axioms packed
#print axioms lookup
end Sigfactory.KeywordHash
