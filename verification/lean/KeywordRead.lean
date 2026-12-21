import KeywordHash

namespace Sigfactory.KeywordRead
open KeywordHash KeywordPacket

-- Token zero is Ruby nil. A missing packet is a binding failure,
-- distinct from an absent key in a successfully received hash.
inductive Result where
  | unbound | keyError | value (token : Nat)
  deriving DecidableEq

def read (strict : Bool) (entries : Option Defaults.Named) (k : Nat) : Result :=
  match entries with
  | none => .unbound
  | some xs =>
    match xs.lookup k with
    | some v => .value v
    | none => if strict then .keyError else .value 0

theorem classify (strict : Bool) (names : List Nat) (initial : Nat → Nat)
    (writes : Nat → List Nat) (k : Nat) :
    read strict (pack names initial writes) k =
      if names = [] then .unbound
      else if k ∈ names then .value (current initial writes k)
      else if strict then .keyError else .value 0 := by
  unfold pack
  split
  · rename_i h
    rw [ArgumentBinding.takes_iff_binds, shape] at h
    by_cases m : k ∈ names <;> simp [read, h, packet, KeywordPacket.find, m]
  · rename_i h
    rw [ArgumentBinding.takes_iff_binds, shape] at h
    simp_all [read]

-- A known key says nothing about a particular execution's value tag.
theorem present (names : List Nat) (k : Nat) (h : k ∈ names)
    (initial : Nat → Nat) (writes : Nat → List Nat) (strict : Bool) :
    read strict (pack names initial writes) k = .value (current initial writes k) := by
  have ne : names ≠ [] := by intro e; simp [e] at h
  simp [classify, h, ne]

theorem typed (names : List Nat) (k : Nat) (h : k ∈ names)
    (initial : Nat → Nat) (writes : Nat → List Nat) (accept : Nat → Prop) :
    (∃ v, read false (pack names initial writes) k = .value v ∧ accept v) ↔
      accept (current initial writes k) := by
  simp [present names k h]

#print axioms classify
#print axioms typed
end Sigfactory.KeywordRead

namespace Sigfactory.KeywordRead
open KeywordHash

-- Only compare calls that have actually bound the parent.
theorem fetchDiff (names : List Nat) (h : names ≠ []) (initial : Nat → Nat)
    (writes : Nat → List Nat) (k : Nat) :
    read false (pack names initial writes) k = read true (pack names initial writes) k ↔
      k ∈ names := by
  by_cases m : k ∈ names <;> simp [classify, h, m]

#print axioms fetchDiff
end Sigfactory.KeywordRead
