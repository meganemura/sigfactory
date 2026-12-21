import Withdrawal

namespace Withdrawal.ChunkPreservation

-- A sequence of cuts, with the unconsumed suffix as the last block.
-- In particular a zero cut is empty and a cut beyond the end is harmless.
def blocks {α : Type} (xs : List α) : List Nat → List (List α)
  | [] => [xs]
  | n :: ns => xs.take n :: blocks (xs.drop n) ns

theorem reassemble {α : Type} (xs : List α) (cuts : List Nat) :
    (blocks xs cuts).flatten = xs := by
  induction cuts generalizing xs with
  | nil => simp [blocks]
  | cons n ns ih => simp [blocks, ih]

-- The consumer runs once on all evidence. Checking pieces separately
-- could lose dependencies or allow duplicate entries across a boundary.
theorem consume {α β : Type} (check : List α → β) (xs : List α) (cuts : List Nat) :
    check (blocks xs cuts).flatten = check xs := by
  rw [reassemble]

abbrev Row := String × Keys × List Ahead × String

def graph (rows : List Row) : Graph where
  members := rows.map Prod.fst
  byKey k := (rows.lookup k).map Prod.fst |>.getD []
  ahead k := (rows.lookup k).map (·.2.1) |>.getD []
  signature k := (rows.lookup k).map (·.2.2) |>.getD ""

theorem withdrawalExact (rows : List Row) (initial out : Keys) (rc ic oc : List Nat) :
    accepts (graph (blocks rows rc).flatten) (blocks initial ic).flatten
      (blocks out oc).flatten = accepts (graph rows) initial out := by
  simp only [reassemble]

theorem greatest (rows : List Row) (initial out : Keys) (rc ic oc : List Nat)
    (h : accepts (graph (blocks rows rc).flatten) (blocks initial ic).flatten
      (blocks out oc).flatten = true) : Greatest (graph rows) initial out :=
  accepted _ _ _ ((withdrawalExact rows initial out rc ic oc).symm.trans h)

#guard (blocks ["a", "a", "b"] [1, 0, 1, 8]).flatten == ["a", "a", "b"]
#guard (graph [[("a", ["b"], [], "first")], [("a", [], [], "last")]].flatten).signature "a" == "first"
-- Independently validating each piece can retain a stale dependent.
private def leftRows : List Row := [("a", ["b"], [], "s")]
private def rightRows : List Row := [("b", [], [.other], "s")]
#guard accepts (graph leftRows) ["a"] ["a"]
#guard accepts (graph rightRows) ["b"] []
#guard !accepts (graph [leftRows, rightRows].flatten) ["a", "b"] ["a"]
#guard accepts (graph [leftRows, rightRows].flatten) ["a", "b"] []
end Withdrawal.ChunkPreservation
