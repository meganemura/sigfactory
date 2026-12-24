/- What a method of Rails asks of a value it is handed, for every
   application.

   A row names the methods that the body calls on the value in every run
   that comes back, in groups: one of each group is enough, as `dom_id`
   takes a class, or what answers `to_model`, or what answers `to_key`. It
   says apart whether nil and false come back too. A call of a method that
   a value lacks raises, so the run does not come back (`run`).

   So a run that made every call of a row comes back only for a value that
   the row takes (`comes_back_only_for_the_taken`), and a body of the app
   whose every run hands its parameter there comes back for no other
   either (`handed_on_is_taken`). A row that names nothing takes every
   object (`any_takes_every_object`): the type that it gives a parameter
   refuses none.
   Ruby decodes the observations of one run. -/
namespace Sigfactory.HandedValues

/-- A value as a body tells it: nil, false, or an object with what it
    answers beside what every object does. -/
inductive Value where
  | empty
  | no
  | object (answers : List String)

structure Row where
  asks : List (List String)
  nil : Bool
  no : Bool

/-- What the type of the row holds. -/
def Row.takes (row : Row) : Value → Bool
  | .empty => row.nil
  | .no => row.no
  | .object answers => row.asks.all fun group => group.any fun name => answers.contains name

/-- One call of a body on the value: it goes on where the value answers
    one of the names it tries. -/
def step (value : Value) (group : List String) : Bool :=
  match value with
  | .object answers => group.any fun name => answers.contains name
  | _ => false

/-- A run of a body on a value: a test that lets nil or false out first,
    then each of its calls in turn, up to the first that raises. -/
def run (row : Row) (calls : List (List String)) (value : Value) : Bool :=
  match value with
  | .empty => row.nil
  | .no => row.no
  | .object _ => calls.all (step value)

/-- The calls of a run hold those of the row, with any others. -/
theorem comes_back_only_for_the_taken (row : Row) (calls : List (List String)) (value : Value)
    (made : ∀ group ∈ row.asks, group ∈ calls) (h : run row calls value = true) : row.takes value = true := by
  cases value with
  | empty => exact h
  | no => exact h
  | object answers =>
    simp only [run, List.all_eq_true] at h
    simp only [Row.takes, List.all_eq_true]
    intro group found
    exact h group (made group found)

/-- A body of the app that comes back only where the method it hands its
    parameter to did. -/
theorem handed_on_is_taken (row : Row) (calls : List (List String)) (body : Value → Bool)
    (made : ∀ group ∈ row.asks, group ∈ calls)
    (hands : ∀ value, body value = true → run row calls value = true) (value : Value)
    (h : body value = true) : row.takes value = true :=
  comes_back_only_for_the_taken row calls value made (hands value h)

theorem any_takes_every_object (row : Row) (h : row.asks = []) (answers : List String) :
    row.takes (.object answers) = true := by
  simp [Row.takes, h]

/-- The methods that the conformance runs. -/
inductive Call where
  | sanitize
  | status
  | send_file
  | image_tag
  | dom_id
  | verify
  | find_signed
  | file_field
  | route
  | anchor

def signed : Row := { asks := [["valid_encoding?"], ["length"], ["[]"]], nil := false, no := false }

def anything : Row := { asks := [], nil := true, no := true }

def Call.row : Call → Row
  | .sanitize => { asks := [["empty?"]], nil := true, no := true }
  | .status => { asks := [["Symbol", "to_i"]], nil := true, no := true }
  | .send_file => { asks := [["String", "to_path", "to_str"]], nil := false, no := false }
  | .image_tag => { asks := [["symbolize_keys"]], nil := false, no := false }
  | .dom_id => { asks := [["Class", "to_model", "to_key"]], nil := false, no := false }
  | .verify => signed
  | .find_signed => signed
  | .file_field => anything
  | .route => { asks := [["to_param"]], nil := false, no := false }
  | .anchor => anything

def Value.isObject : Value → Bool
  | .object _ => true
  | _ => false

/-- No call came back with a value that its row does not take, and a row
    that names nothing took every object. -/
def agrees (seen : List (Call × Value × Bool)) : Bool :=
  !seen.isEmpty && seen.all fun (call, value, back) =>
    (!back || call.row.takes value) && (!(call.row.asks.isEmpty && value.isObject) || back)

theorem agrees_sound (seen : List (Call × Value × Bool)) (h : agrees seen = true) :
    ∀ row ∈ seen, row.2.2 = true → row.1.row.takes row.2.1 = true := by
  intro row found back
  simp only [agrees, Bool.and_eq_true, List.all_eq_true] at h
  have same := (h.2 row found).1
  rw [back] at same
  simpa using same

end Sigfactory.HandedValues
