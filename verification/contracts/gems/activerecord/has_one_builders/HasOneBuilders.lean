/- What build_x, create_x, and create_x! of a has_one give, for every
   owner, every attribute, and every target.

   All three end in `klass.new(attributes)` of the target's class, which
   raises for a name that the target has no attribute of. create_x and
   create_x! ask first whether the owner is saved and raise where it is
   not. create_x gives the record whether it was saved or not, and
   create_x! raises where it was not. The model speaks of an owner that has
   no record there yet, or one that can be let go: README.md says what
   happens else. Ruby decodes what one run saw. -/
namespace Sigfactory.HasOneBuilders

inductive Method where
  | build
  | create
  | createBang
  deriving DecidableEq

/-- A call with one attribute: whether the owner is saved, whether the
    target and the owner have an attribute of the name, and whether the
    record is valid with the value. -/
structure Call where
  method : Method
  ownerSaved : Bool
  onTarget : Bool
  onOwner : Bool
  valid : Bool
  deriving DecidableEq

inductive Value where
  /-- A record of the target that is not saved. -/
  | built
  /-- A record of the target that is saved. -/
  | saved
  /-- ActiveModel::UnknownAttributeError. -/
  | unknown
  /-- ActiveRecord::RecordNotSaved. -/
  | notSaved
  /-- ActiveRecord::RecordInvalid. -/
  | invalid
  | other
  deriving DecidableEq

/-- `klass.new(attributes)`, then what the method does with the record. -/
def made (call : Call) : Value :=
  if !call.onTarget then .unknown
  else match call.method, call.valid with
    | .build, _ => .built
    | .create, true | .createBang, true => .saved
    | .create, false => .built
    | .createBang, false => .invalid

def gives (call : Call) : Value :=
  match call.method with
  | .build => made call
  | .create | .createBang => if call.ownerSaved then made call else .notSaved

/-- A value is a record of the target. -/
def isRecord : Value → Bool
  | .built | .saved => true
  | _ => false

/-- The columns of the owner decide nothing. -/
theorem owner_columns_do_not_count (call : Call) (onOwner : Bool) : gives { call with onOwner } = gives call := by
  cases call with | mk method ownerSaved onTarget _ valid => cases method <;> rfl

/-- A call that gives a record was handed an attribute of the target. -/
theorem a_record_takes_the_targets_attributes (call : Call) (h : isRecord (gives call) = true) : call.onTarget = true := by
  cases call with | mk method ownerSaved onTarget onOwner valid =>
    cases method <;> cases ownerSaved <;> cases onTarget <;> simp_all [gives, made, isRecord]

/-- build_x never saves the record it makes, and does not ask whether the
    owner is saved. -/
theorem build_gives_an_unsaved_record (call : Call) (build : call.method = .build) (known : call.onTarget = true) : gives call = .built := by
  simp [gives, made, build, known]

/-- What create_x! gives is always saved. -/
theorem create_bang_gives_a_saved_record (call : Call) (bang : call.method = .createBang) (h : isRecord (gives call) = true) : gives call = .saved := by
  cases call with | mk method ownerSaved onTarget onOwner valid =>
    subst bang; cases ownerSaved <;> cases onTarget <;> cases valid <;> simp_all [gives, made, isRecord]

/-- What the conformance saw: each call with what it gave. -/
def agrees (seen : List (Call × Value)) : Bool :=
  !seen.isEmpty && seen.all (fun row => decide (row.2 = gives row.1))

theorem agrees_sound (seen : List (Call × Value)) (h : agrees seen = true) : ∀ row ∈ seen, row.2 = gives row.1 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.HasOneBuilders
