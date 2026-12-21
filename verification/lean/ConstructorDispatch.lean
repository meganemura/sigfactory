import ParameterPositions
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

theorem retained (k : Nat) (ws : List Write) (h : Heap)
    (ok : disjoint k ws = true) : ws.foldl put h k = h k := by
  induction ws generalizing h with
  | nil => rfl
  | cons w tail ih =>
    simp only [disjoint, List.all_cons, Bool.and_eq_true, bne_iff_ne] at ok
    rw [List.foldl_cons, ih _ ok.2]
    simp [put, Ne.symm ok.1]

def unary : Shape := ⟨1, 0, false, 0⟩

def bindOne (args : List Nat) : Option Nat := do
  guard (args.length == 1)
  let i ← ParameterPositions.atSlot unary args.length .pre 0
  args[i]?

-- Bare super forwards the current local, unchanged in this fragment.
def viaSuper (args : List Nat) : Option Nat := do
  let localValue ← bindOne args
  bindOne [localValue]

def Stored (child : Write) (base : Nat) (tail : List Write)
    (h : Heap) (arg : Nat) : Prop :=
  let ws := (base,arg) :: tail
  let early := ws.foldl put (put h child)
  viaSuper [arg] = some arg ∧ early = put (ws.foldl put h) child ∧
    early base = some arg ∧ early child.1 = some child.2

theorem forwarded (child : Write) (base : Nat) (tail : List Write)
    (h : Heap) (arg : Nat)
    (apart : disjoint child.1 ((base,arg) :: tail) = true)
    (safe : disjoint base tail = true) : Stored child base tail h arg := by
  refine ⟨rfl, commute _ _ _ apart, ?_, ?_⟩
  · rw [List.foldl_cons, retained base tail _ safe]
    simp [put]
  · rw [retained _ _ _ apart]
    simp [put]

#print axioms forwarded
end Sigfactory.ConstructorDispatch
