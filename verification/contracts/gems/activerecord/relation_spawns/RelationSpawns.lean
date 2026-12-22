/- Which relation class a query method gives, for every application.

   A model has a relation class and an association relation class. A query
   method copies its receiver (`spawn`) and sets a value of the copy. Where
   the receiver is the scope that is open on the model, the copy is one of
   the model's `all`, which is then a copy of that scope, so of the same
   class. A collection hands the call to its scope, an association relation
   made for it, or a copy of the open scope where that belongs to the
   collection, which is one too. The model's own object starts from `all`:
   the open scope's copy, or a new relation where none is open. `unscoped`
   starts a new relation whatever is open.

   So the result's class follows from the receiver, and from the open scope
   for the model's own object alone. A chain of query methods keeps the
   class (`chain_keeps_class`). Ruby decodes the shipped types of one run. -/
namespace Sigfactory.RelationSpawns

/-- The two classes, and one that a wrong type could name. -/
inductive Class where
  | relation | associated | other
  deriving DecidableEq

/-- The relation class of an open scope: `scoping` runs on one of the two. -/
inductive Open where
  | nothing | relation | associated

def Open.start : Open → Class
  | .nothing | .relation => .relation
  | .associated => .associated

inductive Receiver where
  | relation | associated | collection | model
  deriving DecidableEq

inductive Method where
  | spawn | unscoped
  deriving DecidableEq

/-- A copy of a relation: of `all` where it is the open scope, whose copy
    `all` gives, else its own clone. -/
def copy (receiver : Class) (isOpen : Bool) (openScope : Open) (_same : isOpen = true → openScope.start = receiver) : Class :=
  if isOpen then openScope.start else receiver

theorem copy_keeps (receiver : Class) (isOpen : Bool) (openScope : Open) (same : isOpen = true → openScope.start = receiver) :
    copy receiver isOpen openScope same = receiver := by
  unfold copy
  split
  · next h => exact same h
  · rfl

/-- The class a method gives on a receiver, with the scope that is open. -/
def give (openScope : Open) : Receiver → Method → Class
  | .relation, .spawn => .relation
  | .associated, .spawn => .associated
  | .collection, .spawn => .associated
  | .model, .spawn => openScope.start
  | _, .unscoped => .relation

/-- What a relation of a class receives a next call as. -/
def Class.receiver : Class → Receiver
  | .associated => .associated
  | _ => .relation

/-- Any number of query methods after the first keep its class. -/
theorem chain_keeps_class (openScope : Open) (start : Class) (known : start ≠ .other) (calls : Nat) :
    (Nat.rec (motive := fun _ => Class) start (fun _ given => give openScope given.receiver .spawn) calls) = start := by
  induction calls with
  | zero => rfl
  | succ _ ih => simp only [ih]; cases start <;> simp_all [give, Class.receiver]

/-- The classes a type has to name: each one that some open scope gives. -/
def classes (receiver : Receiver) (method : Method) : List Class :=
  [Open.nothing, .relation, .associated].map fun openScope => give openScope receiver method

theorem classes_complete (openScope : Open) (receiver : Receiver) (method : Method) : give openScope receiver method ∈ classes receiver method := by
  cases openScope <;> simp [classes]

/-- A type of the shipped file: the receiver, the method, and the classes
    its result names. It is wide enough, and names no class for nothing. -/
def agrees (rows : List (Receiver × Method × List Class)) : Bool :=
  !rows.isEmpty && rows.all fun row =>
    (classes row.1 row.2.1).all (row.2.2.contains ·) && row.2.2.all ((classes row.1 row.2.1).contains ·)

/-- For each shipped type, what the method gives is one of the classes it
    names, whatever scope is open. -/
theorem agrees_sound (rows : List (Receiver × Method × List Class)) (h : agrees rows = true) :
    ∀ row ∈ rows, ∀ openScope, give openScope row.1 row.2.1 ∈ row.2.2 := by
  intro row member openScope
  simp only [agrees, Bool.and_eq_true, List.all_eq_true] at h
  have wide := (h.2 row member).1 _ (classes_complete openScope row.1 row.2.1)
  simpa using wide

end Sigfactory.RelationSpawns
