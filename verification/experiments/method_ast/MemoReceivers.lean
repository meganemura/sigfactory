import MemoWrites

namespace MemoReceivers
open MemoWrites MemoConstructor MemoResult

structure Owner where
  id : Nat
  chain : List Nat
  rooted : Bool

def mayShare (a b : Owner) :=
  !a.rooted || !b.rooted || a.chain.contains b.id || b.chain.contains a.id

-- In single inheritance two class owners of one receiver are comparable.
def Comparable (a b : Owner) :=
  b.id ∈ a.chain ∨ a.id ∈ b.chain

theorem keep (a b : Owner) (same : a.rooted = true → b.rooted = true → Comparable a b) :
    mayShare a b = true := by
  cases ha : a.rooted <;> cases hb : b.rooted <;> simp [mayShare, ha, hb]
  exact same ha hb

def reduce (reader : Owner) (writers : List Owner) : List Write :=
  if writers.any (mayShare reader) then [.cached, .foreign] else [.cached]

theorem exclude (reader : Owner) (writers : List Owner)
    (ok : closed (reduce reader writers) = true) (w : Owner) (site : w ∈ writers) :
    ¬ (reader.rooted = true → w.rooted = true → Comparable reader w) := by
  intro overlap
  have hit : writers.any (mayShare reader) = true :=
    List.any_eq_true.mpr ⟨w, site, keep reader w overlap⟩
  simp [reduce, hit, closed] at ok

theorem result {reader writers m v} (ok : closed (reduce reader writers) = true)
    (valid : Reach m (reduce reader writers) v) (id : Nat) :
    tag (memo m id v) = .named m := safe ok valid id

#print axioms exclude
#print axioms result
end MemoReceivers
