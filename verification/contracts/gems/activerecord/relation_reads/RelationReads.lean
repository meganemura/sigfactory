/- What the reads of a relation's records give, for every application.

   A relation that nothing groups holds the rows of one query, all
   records of the model. `to_a` gives them as an Array (`records.dup`),
   `count`, `size`, and `length` how many there are, whether the rows were
   loaded (`records.length`) or the database counted them (`count(:all)`),
   and `empty?`, `any?`, `none?`, `one?`, and `many?` whether there are as
   many as each asks for. A predicate that has loaded no rows counts at
   most two of them (`limit(2).count`), which gives the same answer
   (`limited_answers`).

   A grouped relation counts by the values of its group, so its count and
   size are a Hash (`grouped_count_is_no_number`). The contract stands
   only where nothing groups the relation. Ruby decodes the shipped types
   of one run. -/
namespace Sigfactory.RelationReads

inductive Read where
  | to_a | to_ary | records | count | size | length | empty | any | none | one | many
  deriving DecidableEq

/-- A relation: the rows its query gives, and, where it is grouped, the
    value of the group each row falls in. -/
structure Relation (R : Type) where
  rows : List R
  group : Option (R → Nat)

inductive Value (R : Type) where
  | records (rows : List R)
  | count (number : Nat)
  | truth (answer : Bool)
  | counts (byGroup : List (Nat × Nat))

section
variable {R : Type}

def counted (relation : Relation R) : Value R :=
  match relation.group with
  | none => .count relation.rows.length
  | some key => .counts ((relation.rows.map key).eraseDups.map fun value => (value, (relation.rows.filter (key · == value)).length))

/-- What each read gives. -/
def give (relation : Relation R) : Read → Value R
  | .to_a | .to_ary | .records => .records relation.rows
  | .length => .count relation.rows.length
  | .count | .size => counted relation
  | .empty | .none => .truth (relation.rows.length == 0)
  | .any => .truth (relation.rows.length != 0)
  | .one => .truth (relation.rows.length == 1)
  | .many => .truth (decide (relation.rows.length > 1))

/-- What a written result says: the model's records, a count, a truth
    value, or something else. -/
inductive Kind where
  | records | count | truth | other
  deriving DecidableEq

def Value.kind : Value R → Kind
  | .records _ => .records
  | .count _ => .count
  | .truth _ => .truth
  | .counts _ => .other

def modelled : Read → Kind
  | .to_a | .to_ary | .records => .records
  | .count | .size | .length => .count
  | .empty | .any | .none | .one | .many => .truth

/-- On a relation that nothing groups, each read gives a value of the
    kind the contract writes. -/
theorem ungrouped_kind (rows : List R) (read : Read) : (give ⟨rows, none⟩ read).kind = modelled read := by
  cases read <;> rfl

theorem grouped_count_is_no_number (rows : List R) (key : R → Nat) :
    (give ⟨rows, some key⟩ .count).kind = .other ∧ (give ⟨rows, some key⟩ .size).kind = .other := ⟨rfl, rfl⟩

/-- A predicate that counts at most two rows answers as one that counts
    them all. -/
theorem limited_answers (rows : List R) :
    ((rows.take 2).length == 1) = (rows.length == 1) ∧ decide ((rows.take 2).length > 1) = decide (rows.length > 1) := by
  match rows with
  | [] => exact ⟨rfl, rfl⟩
  | [_] => exact ⟨rfl, rfl⟩
  | _ :: _ :: rest => simp

end

/-- What the shipped types say, for each read on each receiver. -/
def agrees (rows : List (Read × Kind)) : Bool :=
  !rows.isEmpty && rows.all (fun row => decide (row.2 = modelled row.1))

theorem agrees_sound (rows : List (Read × Kind)) (h : agrees rows = true) : ∀ row ∈ rows, row.2 = modelled row.1 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.RelationReads
