/- valid? and invalid?, for every object and whatever its callbacks do.

   The checks run inside the validation callbacks. Where a before callback
   halts, the callbacks give false. Where an around callback never yields,
   they give the nil they started with. Else they give whether the object
   holds no error. A record asks its errors once more after the callbacks,
   so an error that one of them adds after counts there. -/
namespace Sigfactory.Validity

inductive Answer where
  | yes | no | nothing
  deriving DecidableEq

/-- How the callbacks went: they ran the checks, one before them halted, or
    one around them kept the block. -/
inductive Way where
  | yielded | halted | kept
  deriving DecidableEq

def answer (value : Bool) : Answer := if value then .yes else .no

/-- `env.value`, which starts as nil and takes `!env.halted && yield`. -/
def callbacks (way : Way) (checks : Bool) : Answer :=
  match way with
  | .yielded => answer checks
  | .halted => .no
  | .kept => .nothing

/-- `errors.empty? && output` of a record, and the output of an object. The
    checks clear the errors first, so only what ran can have left one. -/
def valid (record : Bool) (way : Way) (failed after : Bool) : Answer :=
  let output := callbacks way (!failed)
  if record && (way == .yielded && failed || after) then .no else output

/-- Ruby's `!`. -/
def negated : Answer → Answer
  | .yes => .no
  | _ => .yes

theorem valid_is_nil_only_for_a_kept_block (record : Bool) (way : Way) (failed after : Bool) (h : valid record way failed after = .nothing) : way = .kept := by
  cases record <;> cases way <;> cases failed <;> cases after <;> simp_all [valid, callbacks, answer]

theorem invalid_is_never_nil (value : Answer) : negated value ≠ .nothing := by
  cases value <;> simp [negated]

/-- What the conformance saw: whether it was a record, how the callbacks
    went, whether a check failed, whether a callback added an error after,
    and what valid? and invalid? gave. -/
abbrev Row := Bool × Way × Bool × Bool × Answer × Answer

def holds (row : Row) : Bool :=
  let expected := valid row.1 row.2.1 row.2.2.1 row.2.2.2.1
  decide (row.2.2.2.2.1 = expected) && decide (row.2.2.2.2.2 = negated expected)

def agrees (seen : List Row) : Bool := !seen.isEmpty && seen.all holds

theorem agrees_sound (seen : List Row) (h : agrees seen = true) :
    ∀ row ∈ seen, (row.2.2.2.2.1 = .nothing → row.2.1 = .kept) ∧ row.2.2.2.2.2 ≠ .nothing := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, holds, decide_eq_true_eq] at h
  intro row member
  obtain ⟨first, second⟩ := h.2 row member
  rw [first, second]
  exact ⟨valid_is_nil_only_for_a_kept_block _ _ _ _, invalid_is_never_nil _⟩

end Sigfactory.Validity
