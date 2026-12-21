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
end Sigfactory.HandlerMembership
