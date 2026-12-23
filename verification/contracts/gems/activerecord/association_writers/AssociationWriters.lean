/- What the writer of a belongs_to takes, for every application.

   The writer hands its value to `BelongsToAssociation#replace`, which
   asks nothing of nil and false, and hands any other value to
   `raise_on_type_mismatch!`, which raises unless the value `is_a?` the
   class of the association. A call that assigns a hash of attributes
   runs the writers of the names in order, and a writer that raises ends
   the call.

   So a call comes back with a value under the name of a belongs_to only
   where the value is nil, false, or an object of the class
   (`assigned_is_taken`), whatever the other attributes are. A method
   whose every run makes such a call with its parameter therefore comes
   back only for such a value (`comes_back_only_for_the_class`), and no
   value of that kind makes the writer raise (`taken_is_written`).
   Ruby decodes the observations of one run. -/
namespace Sigfactory.AssociationWriters

/-- A value as the writer tells it: nil, false, or an object, which is or
    is not of the class of the association. -/
inductive Value where
  | empty
  | no
  | object (ofClass : Bool)
  deriving DecidableEq

/-- What the class of the association holds, with nil and false. -/
def Value.taken : Value → Bool
  | .empty => true
  | .no => true
  | .object ofClass => ofClass

/-- `raise_on_type_mismatch!(record) if record`: none where it raises. A
    Rails after 8.1 raises something else for false. Then a call comes back
    for one value less, and the claim, which takes false, holds as well. -/
def replace : Value → Option Value
  | .object false => none
  | value => some value

theorem taken_is_written (value : Value) (h : value.taken = true) : replace value = some value := by
  cases value with
  | empty => rfl
  | no => rfl
  | object ofClass => cases ofClass <;> simp_all [Value.taken, replace]

theorem written_is_taken (value : Value) (h : (replace value).isSome = true) : value.taken = true := by
  cases value with
  | empty => rfl
  | no => rfl
  | object ofClass => cases ofClass <;> simp_all [Value.taken, replace]

/-- One attribute of a hash: a belongs_to with its value, or another name,
    whose writer comes back or raises. -/
inductive Attribute where
  | belongsTo (value : Value)
  | other (comesBack : Bool)

def Attribute.write : Attribute → Bool
  | .belongsTo value => (replace value).isSome
  | .other comesBack => comesBack

/-- `_assign_attributes`: each writer in turn, up to the first that
    raises. -/
def assign : List Attribute → Bool
  | [] => true
  | first :: rest => first.write && assign rest

theorem assigned_is_taken (attributes : List Attribute) (value : Value)
    (h : assign attributes = true) (given : Attribute.belongsTo value ∈ attributes) : value.taken = true := by
  induction attributes with
  | nil => cases given
  | cons first rest ih =>
    simp only [assign, Bool.and_eq_true] at h
    cases given with
    | head => exact written_is_taken value h.1
    | tail _ later => exact ih h.2 later

/-- A body that comes back only where its calls did, one of which assigned
    the parameter to a belongs_to. -/
theorem comes_back_only_for_the_class (body : Value → Bool) (attributes : Value → List Attribute)
    (every_run : ∀ value, body value = true → assign (attributes value) = true)
    (hands : ∀ value, Attribute.belongsTo value ∈ attributes value) (value : Value)
    (h : body value = true) : value.taken = true :=
  assigned_is_taken (attributes value) value (every_run value h) (hands value)

/-- The values the conformance hands over. -/
inductive Given where
  | target
  | below
  | empty
  | other
  | yes
  | key
  | hash
  | wrapped

/-- Each as the writer tells it. An object that hands its calls on to a
    target is no object of the target's class. -/
def Given.value : Given → Value
  | .target => .object true
  | .below => .object true
  | .empty => .empty
  | .other => .object false
  | .yes => .object false
  | .key => .object false
  | .hash => .object false
  | .wrapped => .object false

/-- Whether each call came back exactly where the model says. -/
def agrees (seen : List (Given × Bool)) : Bool :=
  !seen.isEmpty && seen.all fun (given, back) => back == (replace given.value).isSome

theorem agrees_sound (seen : List (Given × Bool)) (h : agrees seen = true) :
    ∀ row ∈ seen, row.2 = true → row.1.value.taken = true := by
  intro row found back
  simp only [agrees, Bool.and_eq_true, List.all_eq_true] at h
  have same := h.2 row found
  rw [back] at same
  exact written_is_taken row.1.value (by simpa using same.symm)

end Sigfactory.AssociationWriters
