import PartialLookup

namespace Sigfactory.ScopeDispatch
open Lookup PartialLookup

-- Each path lists required sends for one reachable receiver context.
-- The caller must supply complete paths and the reviewed target IDs.
structure Send where
  chain : List (Option Slot)
  target : Nat

def pinned (s : Send) := winner s.chain == some s.target

def check (paths : List (List Send)) :=
  !paths.isEmpty && paths.all (fun p => !p.isEmpty && p.all pinned)

theorem exactPaths (paths : List (List Send)) :
    check paths = true ↔ paths ≠ [] ∧
      ∀ p ∈ paths, p ≠ [] ∧ ∀ s ∈ p, ∀ ys, Fits s.chain ys → resolve ys = some s.target := by
  simp [check, List.all_eq_true, pinned, exactWinner]

theorem knownDispatch (paths : List (List Send)) (ok : check paths = true)
    (required : Send → Prop) (covered : ∀ s, required s → ∃ p ∈ paths, s ∈ p)
    (s : Send) (needed : required s) (ys) (fit : Fits s.chain ys) :
    resolve ys = some s.target := by
  obtain ⟨p, hp, hs⟩ := covered s needed
  exact ((exactPaths paths).mp ok).2 p hp |>.2 s hs ys fit

private def wrapper : Send := ⟨[some (.body 1)], 1⟩
private def standard : Send := ⟨[some .miss, some (.body 2)], 2⟩
private def extended : Send := ⟨[some (.body 3), some (.body 2)], 2⟩
#guard check [[wrapper, standard]]
#guard !check [[wrapper, standard], [wrapper, extended]]
#guard !check [[wrapper, ⟨[none, some (.body 2)], 2⟩]]
#guard check [[wrapper, ⟨[some (.body 2), none], 2⟩]]
#guard !check [[]]
#guard !check []

#print axioms knownDispatch
end Sigfactory.ScopeDispatch
