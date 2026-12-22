/- The record of a RecordInvalid, for every way Active Record raises one.

   The error keeps the argument it was made with, where that is not nil.
   Each of Active Record's own raises hands it a record: the one that
   failed to validate, the owner of a collection, or the record a singular
   association built (`raised_holds_a_record`). An error made with no
   argument holds nil, whatever else happened (`bare_holds_none`), which is
   why the type stands only where the app makes none. Ruby decodes the
   observations of one run. -/
namespace Sigfactory.InvalidRecords

/-- What an object is: an Active Record object by a number, or not one. -/
inductive Object where
  | record (id : Nat)
  | other
  deriving DecidableEq, Repr

/-- `def initialize(record = nil)`: the error's variable. -/
def made (argument : Option Object) : Option Object := argument

inductive Way where
  | validation   -- raise_validation_error, on self
  | collection   -- save_collection_association, on the owner
  | singular     -- _create_record, on the record it built
  deriving DecidableEq, Repr

/-- The object at fault in each way: always a record. -/
structure Save where
  self : Nat
  owner : Nat
  built : Nat

def raised (save : Save) : Way → Option Object
  | .validation => made (some (.record save.self))
  | .collection => made (some (.record save.owner))
  | .singular => made (some (.record save.built))

theorem raised_holds_a_record (save : Save) (way : Way) : ∃ id, raised save way = some (.record id) := by
  cases way <;> exact ⟨_, rfl⟩

theorem bare_holds_none : made none = none := rfl

def isRecord : Option Object → Bool
  | some (.record _) => true
  | _ => false

/-- What the conformance saw: the way, whether the error held the object at
    fault, and whether that was a record. -/
def agrees (seen : List (Way × Bool × Bool)) : Bool :=
  !seen.isEmpty && seen.all (fun row => row.2.1 && row.2.2 == isRecord (raised ⟨0, 1, 2⟩ row.1))

theorem agrees_sound (seen : List (Way × Bool × Bool)) (h : agrees seen = true) :
    ∀ row ∈ seen, row.2 = (true, true) := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  intro row hr
  obtain ⟨way, same, record⟩ := row
  have := h.2 _ hr
  cases way <;> simp_all [isRecord, raised, made]

end Sigfactory.InvalidRecords
