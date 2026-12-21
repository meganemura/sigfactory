import PermitOrder

namespace Sigfactory.PermitPairs
open PermitOrder PermitDiff PermitSuffix StrongParameters ParametersMerge

variable (names : Nat → Name) (kind : Nat → Input) (token : Nat → Nat)
  (ks : List Nat) (key id : Nat)

def pairs (fs : List Nat) :=
  (write (order names ks fs) key).map fun i =>
    (i, result names kind token key id (.text i) fs)

def entry (i : Nat) := (i, some (if i = key then id + 1 else token i))

theorem normal (fs : List Nat)
    (complete : ∀ i, i ∈ ks ↔ permittedScalar (kind i) = true) :
    pairs names kind token ks key id fs =
      (write (order names ks fs) key).map (entry token key id) := by
  apply List.map_congr_left
  intro i hi
  unfold result entry
  rw [(observation ..).1]
  simp only [canonical, ParametersMerge.read]
  by_cases eq : i = key
  · simp [eq]
  · have mem : i ∈ order names ks fs := by
      unfold write at hi
      split at hi
      · exact hi
      · simpa [eq] using hi
    simp [eq, (PermitOrder.selected names ks fs kind token i complete).mp mem]

theorem exact (a b : List Nat)
    (complete : ∀ i, i ∈ ks ↔ permittedScalar (kind i) = true) :
    pairs names kind token ks key id a = pairs names kind token ks key id b ↔
      write (order names ks a) key = write (order names ks b) key := by
  constructor
  · intro h
    have projected := congrArg (List.map Prod.fst) h
    simpa [pairs, Function.comp_def] using projected
  · intro h
    rw [normal names kind token ks key id a complete,
        normal names kind token ks key id b complete, h]

#print axioms exact
end Sigfactory.PermitPairs
