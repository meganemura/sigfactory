import ConditionalEdits
namespace Sigfactory.HandlerMembership
open Lookup ConditionalEdits

-- One ordinary local layer before inherited lookup. The flag denotes
-- public OR protected, matching Module#instance_methods(false).
inductive Local where
  | absent
  | barrier
  | visibility (listed : Bool)
  | definition (listed : Bool) (id : Nat)

def listed : Local → Bool
  | .visibility b | .definition b _ => b
  | _ => false

def erase : Local → Slot
  | .absent | .visibility _ => .miss
  | .barrier => .blocked
  | .definition _ id => .body id

-- Even a complete body chain loses visibility-only entries.
theorem impossible (tail : List Slot) :
    ¬ ∃ test : Test, ∀ l, test (erase l :: tail) = listed l := by
  rintro ⟨t, h⟩
  have a : t (.miss :: tail) = false := h .absent
  have b : t (.miss :: tail) = true := h (.visibility true)
  simp [a] at b

-- No visibility delegations, and all local definitions listed.
def plain : Local → Bool
  | .visibility _ => false
  | .definition b _ => b
  | _ => true

def localBody : Test
  | .body _ :: _ => true
  | _ => false

theorem plainCorrect (l tail) (ok : plain l = true) :
    localBody (erase l :: tail) = listed l := by
  cases l <;> simp_all [plain, localBody, erase, listed]

-- Unknown membership must retain both branches even if the body is known.
def select (evidence : Option Bool) (yes no : Tree) : List Tree :=
  match evidence with
  | some true => [yes]
  | some false => [no]
  | none => [yes, no]

theorem selected (l : Local) (b yes no) (ok : b = none ∨ b = some (listed l)) :
    (if listed l then yes else no) ∈ select b yes no := by
  rcases ok with rfl | rfl <;> cases h : listed l <;> simp [select]

#print axioms impossible
#print axioms plainCorrect

theorem guarded (l : Local) (b yes no t s)
    (ok : b = none ∨ b = some (listed l))
    (safeBranches : ∀ p ∈ select b yes no,
      (effects (compile t p)).all (DelegateWindow.safe s) = true) :
    DelegateWindow.check s (log s (compile t (if listed l then yes else no))) = true := by
  have chosen := safeBranches _ (selected l b yes no ok)
  exact (DelegateWindow.unordered _ _).mp chosen _ (covered _ _)

#print axioms guarded

-- Each entry belongs to one occurrence, not to the winning owner.
-- Unobserved layer or missing origin must not imply absence.
def atOrigin (rows : List (Option Local)) (origin : Option Nat) : Option Bool :=
  origin.bind fun i => (rows[i]?.join).map listed

theorem located (pre post : List (Option Local)) (l : Local) :
    atOrigin (pre ++ some l :: post) (some pre.length) = some (listed l) := by
  simp [atOrigin]

theorem relocated (pre extra post : List (Option Local)) (l : Local) :
    atOrigin (extra ++ pre ++ some l :: post) (some (extra.length + pre.length)) =
    atOrigin (pre ++ some l :: post) (some pre.length) := by
  rw [← List.length_append, located, located]

theorem hidden (pre post : List Slot) (x y : Local) (id : Nat)
    (hit : resolve pre = some id) :
    resolve (pre ++ erase x :: post) = resolve (pre ++ erase y :: post) := by
  induction pre with
  | nil => contradiction
  | cons s xs ih =>
    cases s with
    | miss => exact ih hit
    | _ => rfl

example : atOrigin [none, some .absent] (some 0) = none := rfl
example : atOrigin [some .absent] (some 1) = none := rfl
example : atOrigin [some .absent] none = none := rfl
#print axioms relocated
#print axioms hidden

-- IDs are assigned by object identity in one live process. A saved
-- offset is usable only for an unambiguous owner and a fresh local row.
abbrev Layer := Nat × Option Local

def observeAt (xs : List Layer) (owner i : Nat) : Option Bool :=
  if (xs.map Prod.fst).count owner == 1 && (xs[i]?).map Prod.fst == some owner
  then atOrigin (xs.map Prod.snd) (some i)
  else none

theorem valid (xs : List Layer) (owner i : Nat) (v : Bool) :
    observeAt xs owner i = some v ↔
      (xs.map Prod.fst).count owner = 1 ∧
      ∃ l, xs[i]? = some (owner, some l) ∧ listed l = v := by
  unfold observeAt atOrigin
  cases h : xs[i]? with
  | none => simp
  | some a =>
    obtain ⟨k, _ | l⟩ := a
    · simp [List.getElem?_map, h]
    · by_cases hk : k = owner <;> by_cases hc : (xs.map Prod.fst).count owner = 1 <;>
        simp [List.getElem?_map, h, hk, hc]

theorem stale (xs : List Layer) (owner i : Nat)
    (moved : (xs[i]?).map Prod.fst ≠ some owner) : observeAt xs owner i = none := by
  simp [observeAt, moved]

#print axioms valid
end Sigfactory.HandlerMembership
