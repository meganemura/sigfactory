/- What `YARD::Registry.all` gives, for every application.

   The model takes an object as its type, a number, and keeps the root
   apart. With no type asked, `all` is the list of what is held without the
   root; with some, it starts with an empty list and adds the objects of
   each. Both ways end in a list (`all` is a total function to one), a
   question for one type gives the objects of that type alone
   (`one_type`), and nothing held gives nothing (`nothing_held`). Ruby
   decodes what the conformance saw. -/
namespace Sigfactory.RegistryLists

def ofType (held : List Nat) (type : Nat) : List Nat := held.filter (· == type)

def all (held : List Nat) : List Nat → List Nat
  | [] => held
  | types => types.foldl (fun list type => list ++ ofType held type) []

theorem one_type (held : List Nat) (type : Nat) : all held [type] = ofType held type := by
  simp [all]

theorem nothing_held (types : List Nat) : all [] types = [] := by
  cases types with
  | nil => rfl
  | cons first rest =>
    have empty : ∀ (asked : List Nat), asked.foldl (fun list type => list ++ ofType [] type) [] = [] := by
      intro asked
      induction asked with
      | nil => rfl
      | cons _ _ ih => simpa [ofType] using ih
    exact empty (first :: rest)

/-- The checker `certify` asks about one run, on a registry that holds one
    object of type 0 and one of type 1: each question, whether the answer
    was an Array, and its size. -/
def agrees (rows : List (List Nat × Bool × Nat)) : Bool :=
  rows.all fun (types, array, size) => array && size == (all [0, 1] types).length

theorem agrees_sound (rows : List (List Nat × Bool × Nat)) (h : agrees rows = true) :
    ∀ row ∈ rows, row.2.1 = true ∧ row.2.2 = (all [0, 1] row.1).length := by
  intro row held
  have one := List.all_eq_true.mp h row held
  simpa [Bool.and_eq_true] using one

end Sigfactory.RegistryLists
