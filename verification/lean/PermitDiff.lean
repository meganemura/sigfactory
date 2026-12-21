import PermitSuffix

namespace Sigfactory.PermitDiff
open PermitTransfer ParametersMerge PermitSuffix StrongParameters RecordMerge

variable (names : Nat → Name) (kind : Nat → Input) (token : Nat → Nat)
  (key id : Nat) (k : Key)

def keeps (filters : List Nat) (i : Nat) :=
  (filters.contains i || (parent names filters i).any filters.contains) &&
    permittedScalar (kind i)

def result (filters : List Nat) :=
  read (merge (permit filters (parent names filters) kind token) key id) k

theorem changed {A : Type} (observe : Cell → A) (a b : List Nat) :
    observe (result names kind token key id k a) ≠
      observe (result names kind token key id k b) ↔
    canonical k ≠ key ∧
    keeps names kind a (canonical k) ≠ keeps names kind b (canonical k) ∧
    observe (some (token (canonical k))) ≠ observe none := by
  unfold result
  rw [(observation ..).1, (observation ..).1]
  by_cases h : canonical k = key
  · simp [h]
  simp only [ite_eq_right h]
  change observe (if keeps names kind a (canonical k) then some (token (canonical k)) else none) ≠
    observe (if keeps names kind b (canonical k) then some (token (canonical k)) else none) ↔ _
  cases ha : keeps names kind a (canonical k) <;>
    cases hb : keeps names kind b (canonical k) <;> simp [h, ne_comm]

def diff {A : Type} [DecidableEq A] (observe : Cell → A) (a b : List Nat) :=
  canonical k != key && keeps names kind a (canonical k) != keeps names kind b (canonical k) &&
    observe (some (token (canonical k))) != observe none

theorem exact {A : Type} [DecidableEq A] (observe : Cell → A) (a b : List Nat) :
    diff names kind token key k observe a b = true ↔
    observe (result names kind token key id k a) ≠
      observe (result names kind token key id k b) := by
  rw [changed]
  simp [diff, and_assoc]

#print axioms exact
end Sigfactory.PermitDiff
