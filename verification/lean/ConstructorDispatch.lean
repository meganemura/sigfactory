import PartialLookup
namespace Sigfactory.ConstructorDispatch
open Lookup PartialLookup

-- Mutable, ordinary ivars, with values fixed before the two orders
-- diverge. None denotes an unset slot, distinct from the nil token.
abbrev Heap := Nat → Option Nat
abbrev Write := Nat × Nat

def put (h : Heap) (w : Write) : Heap :=
  fun k => if k = w.1 then some w.2 else h k

def disjoint (slot : Nat) (ws : List Write) :=
  ws.all fun w => w.1 != slot

theorem commute (w : Write) (ws : List Write) (h : Heap)
    (ok : disjoint w.1 ws = true) :
    ws.foldl put (put h w) = put (ws.foldl put h) w := by
  induction ws generalizing h with
  | nil => rfl
  | cons a rest ih =>
    simp only [disjoint, List.all_cons, Bool.and_eq_true, bne_iff_ne] at ok
    have swap : put (put h w) a = put (put h a) w := by
      funext k
      by_cases e : k = a.1
      · simp [put, e, ok.1]
      · simp [put, e]
    rw [List.foldl_cons, swap, List.foldl_cons, ih _ ok.2]

-- The call in the parent starts lookup on the child. A body ID is
-- tied to its reviewed write list in this model.
theorem selected (snap actual id) (methods : Nat → List Write)
    (first child : Write) (h : Heap)
    (fits : Fits snap actual) (hit : winner snap = some id)
    (apart : disjoint child.1 (first :: methods id) = true) :
    ∃ target, resolve actual = some target ∧
      (first :: methods target).foldl put (put h child) =
        put ((first :: methods target).foldl put h) child :=
  ⟨id, PartialLookup.sound fits hit, commute _ _ _ apart⟩

example : winner [none, some (.body 1)] = none := rfl
example : winner [some (.body 2), some (.body 1)] = some 2 := rfl
#print axioms selected
end Sigfactory.ConstructorDispatch
