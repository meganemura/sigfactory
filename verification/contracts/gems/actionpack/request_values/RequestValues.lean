/- What a read of the parameters of a request gives, for every
   application and every request.

   A request brings values in three ways: the text of a query or a form,
   the segments of the path, and a JSON body. Each builds a tree of
   hashes and lists whose leaves are of a few classes. Rails joins the
   three trees, a controller reads keys out of the result, and a hash is
   given as Parameters. A read moves down the tree and makes no leaf, so
   the value is of one of those classes, however many keys are read, and
   with `presence` after it.

   `a_leaf_of_another_class_comes_out` shows why the app is asked for a
   parser of its own and for code that writes the parameters: what they
   put in comes out. -/
namespace Sigfactory.RequestValues

inductive Class where
  | nothing | truth | integer | float | text | list | parameters | upload
  /-- Any other class. -/
  | other
  deriving DecidableEq

/-- What a request holds under a key. A list says nothing of its
    elements, since its type does not. -/
inductive Tree where
  | leaf (c : Class)
  | list
  | hash (pairs : List (Nat × Tree))

/-- A JSON text, by what the parser makes of it. -/
inductive Json where
  | null | truth | integer | float | text | array
  | object (pairs : List (Nat × Json))

/-- The value that a pair of a query or a form brings: a key with no value
    is nil, and a part of a multipart body with a file name is a file. -/
inductive Part where
  | absent | text | file
  | array
  | object (pairs : List (Nat × Part))

mutual
def ofJson : Json → Tree
  | .null => .leaf .nothing
  | .truth => .leaf .truth
  | .integer => .leaf .integer
  | .float => .leaf .float
  | .text => .leaf .text
  | .array => .list
  | .object pairs => .hash (ofJsons pairs)
def ofJsons : List (Nat × Json) → List (Nat × Tree)
  | [] => []
  | (key, value) :: rest => (key, ofJson value) :: ofJsons rest
end

mutual
def ofPart : Part → Tree
  | .absent => .leaf .nothing
  | .text => .leaf .text
  | .file => .leaf .upload
  | .array => .list
  | .object pairs => .hash (ofParts pairs)
def ofParts : List (Nat × Part) → List (Nat × Tree)
  | [] => []
  | (key, value) :: rest => (key, ofPart value) :: ofParts rest
end

/-- The segments of the path are texts. -/
def ofPath (keys : List Nat) : List (Nat × Tree) := keys.map fun key => (key, .leaf .text)

inductive Body where
  | form (pairs : List (Nat × Part))
  | json (pairs : List (Nat × Json))

def ofBody : Body → List (Nat × Tree)
  | .form pairs => ofParts pairs
  | .json pairs => ofJsons pairs

/-- The joined parameters. The path wins over the query, and the query
    over the body; a read takes the first pair of its key. -/
def parameters (path : List Nat) (query : List (Nat × Part)) (body : Body) : List (Nat × Tree) :=
  ofPath path ++ (ofParts query ++ ofBody body)

/-- `[]` of a hash: nil for a key that is not there. -/
def find (key : Nat) : List (Nat × Tree) → Tree
  | [] => .leaf .nothing
  | (held, tree) :: rest => if held = key then tree else find key rest

def classOf : Tree → Class
  | .leaf c => c
  | .list => .list
  | .hash _ => .parameters

/-- `params[:a][:b]...`: none where a value on the way has no `[]` for a
    symbol, and the read raises. -/
def read : List Nat → Tree → Option Tree
  | [], tree => some tree
  | key :: rest, .hash pairs => read rest (find key pairs)
  | _ :: _, _ => none

/-- `presence` gives the value or nil. -/
def presence (present : Bool) (tree : Tree) : Tree := if present then tree else .leaf .nothing

mutual
def clean : Tree → Bool
  | .leaf c => c != .other
  | .list => true
  | .hash pairs => cleans pairs
def cleans : List (Nat × Tree) → Bool
  | [] => true
  | (_, tree) :: rest => clean tree && cleans rest
end

mutual
theorem json_clean : (json : Json) → clean (ofJson json) = true
  | .null | .truth | .integer | .float | .text | .array => rfl
  | .object pairs => jsons_clean pairs
theorem jsons_clean : (pairs : List (Nat × Json)) → cleans (ofJsons pairs) = true
  | [] => rfl
  | (_, value) :: rest => by simp [ofJsons, cleans, json_clean value, jsons_clean rest]
end

mutual
theorem part_clean : (part : Part) → clean (ofPart part) = true
  | .absent | .text | .file | .array => rfl
  | .object pairs => parts_clean pairs
theorem parts_clean : (pairs : List (Nat × Part)) → cleans (ofParts pairs) = true
  | [] => rfl
  | (_, value) :: rest => by simp [ofParts, cleans, part_clean value, parts_clean rest]
end

theorem path_clean (keys : List Nat) : cleans (ofPath keys) = true := by
  induction keys with
  | nil => rfl
  | cons key rest ih =>
    show (clean (.leaf .text) && cleans (ofPath rest)) = true
    rw [ih]; rfl

theorem cleans_append (left right : List (Nat × Tree)) (hl : cleans left = true) (hr : cleans right = true) :
    cleans (left ++ right) = true := by
  induction left with
  | nil => exact hr
  | cons pair rest ih =>
    obtain ⟨key, tree⟩ := pair
    simp only [cleans, Bool.and_eq_true] at hl
    simp [cleans, hl.1, ih hl.2]

theorem parameters_clean (path : List Nat) (query : List (Nat × Part)) (body : Body) :
    cleans (parameters path query body) = true := by
  apply cleans_append _ _ (path_clean path)
  apply cleans_append _ _ (parts_clean query)
  cases body with
  | form pairs => exact parts_clean pairs
  | json pairs => exact jsons_clean pairs

theorem find_clean (key : Nat) (pairs : List (Nat × Tree)) (h : cleans pairs = true) : clean (find key pairs) = true := by
  induction pairs with
  | nil => rfl
  | cons pair rest ih =>
    obtain ⟨held, tree⟩ := pair
    simp only [cleans, Bool.and_eq_true] at h
    unfold find
    split
    · exact h.1
    · exact ih h.2

theorem read_clean (keys : List Nat) : ∀ tree found, clean tree = true → read keys tree = some found → clean found = true := by
  induction keys with
  | nil => intro tree found h r; simp only [read, Option.some.injEq] at r; exact r ▸ h
  | cons key rest ih =>
    intro tree found h r
    cases tree with
    | leaf c => simp [read] at r
    | list => simp [read] at r
    | hash pairs => exact ih _ _ (find_clean key pairs h) r

/-- Every read that comes back gives a value of one of the listed classes,
    whatever the request holds. -/
theorem read_is_of_a_listed_class (path : List Nat) (query : List (Nat × Part)) (body : Body) (keys : List Nat) (present : Bool) (found : Tree)
    (r : read keys (.hash (parameters path query body)) = some found) : classOf (presence present found) ≠ .other := by
  have h := read_clean keys _ found (show clean (.hash (parameters path query body)) = true from parameters_clean path query body) r
  cases present with
  | false => simp [presence, classOf]
  | true =>
    cases found with
    | leaf c => simpa [presence, classOf, clean] using h
    | list => simp [presence, classOf]
    | hash pairs => simp [presence, classOf]

/-- A pair that code or another parser puts in comes out as it is. -/
theorem a_leaf_of_another_class_comes_out :
    (read [1] (.hash ((1, .leaf .other) :: parameters [] [] (.json [])))).map classOf = some .other := by decide

/-- The ways a value comes into a request. -/
inductive Way where
  | query | form | upload | path | json
  deriving DecidableEq

def brings : Way → Class → Bool
  | .query, c | .form, c => c = .nothing || c = .text || c = .list || c = .parameters
  | .upload, c => c = .upload || c = .list
  | .path, c => c = .text
  | .json, c => c = .nothing || c = .truth || c = .integer || c = .float || c = .text || c = .list || c = .parameters

/-- What the conformance saw on one run: each class is one that the way
    can bring. -/
def agrees (rows : List (Way × List Class)) : Bool :=
  rows.all fun row => row.2.all (brings row.1)

theorem agrees_sound (rows : List (Way × List Class)) (h : agrees rows = true) :
    ∀ row ∈ rows, ∀ c ∈ row.2, c ≠ .other := by
  intro row hr c hc e
  have := List.all_eq_true.mp (List.all_eq_true.mp h row hr) c hc
  subst e
  cases hw : row.1 <;> simp [brings, hw] at this

end Sigfactory.RequestValues
