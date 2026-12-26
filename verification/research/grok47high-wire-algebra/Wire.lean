/-!
JSON values form a closed algebra under the reads a parser's result
supports: looking up a key, taking an index, and walking a list or a
map. The model does not parse text. That a default `JSON.parse` returns
only these values is a premise about the json gem, tested in
`attack.rb` and not proved here.

The model also leaves out mutation by a foreign value,
`create_additions`, `object_class`, and `symbolize_names`. Each of
those is a way a Ruby program leaves the algebra.

Lists and maps are mutual inductives so the walk is structural. A
nested `List Json` is the same idea and a harder recursion in Lean.
-/

namespace WireAlgebra

mutual
  inductive Json where
    | null
    | bool (b : Bool)
    | int (n : Int)
    | str (s : String)
    | arr (xs : Jsons)
    | obj (kvs : Fields)

  inductive Jsons where
    | nil
    | cons (x : Json) (xs : Jsons)

  inductive Fields where
    | nil
    | cons (key : String) (val : Json) (rest : Fields)
end

mutual
  /-- Every value stored in a JSON tree is itself a JSON value. -/
  def closed : Json → Prop
    | .null => True
    | .bool _ => True
    | .int _ => True
    | .str _ => True
    | .arr xs => closedList xs
    | .obj kvs => closedFields kvs

  def closedList : Jsons → Prop
    | .nil => True
    | .cons x xs => closed x ∧ closedList xs

  def closedFields : Fields → Prop
    | .nil => True
    | .cons _ v rest => closed v ∧ closedFields rest
end

mutual
  theorem closed_all : (j : Json) → closed j
    | .null => trivial
    | .bool _ => trivial
    | .int _ => trivial
    | .str _ => trivial
    | .arr xs => closedList_all xs
    | .obj kvs => closedFields_all kvs

  theorem closedList_all : (xs : Jsons) → closedList xs
    | .nil => trivial
    | .cons x xs => ⟨closed_all x, closedList_all xs⟩

  theorem closedFields_all : (kvs : Fields) → closedFields kvs
    | .nil => trivial
    | .cons _ v rest => ⟨closed_all v, closedFields_all rest⟩
end

def lookupFields : Fields → String → Option Json
  | .nil, _ => none
  | .cons k v rest, key => if k == key then some v else lookupFields rest key

def lookup : Json → String → Option Json
  | .obj kvs, key => lookupFields kvs key
  | _, _ => none

def indexList : Jsons → Nat → Option Json
  | .nil, _ => none
  | .cons x _, 0 => some x
  | .cons _ xs, n + 1 => indexList xs n

def index : Json → Nat → Option Json
  | .arr xs, i => indexList xs i
  | _, _ => none

theorem lookupFields_closed : (kvs : Fields) → (key : String) → (v : Json) →
    lookupFields kvs key = some v → closed v
  | .nil, _, _, h => by simp [lookupFields] at h
  | .cons k val rest, key, v, h => by
      simp [lookupFields] at h
      split at h
      · cases h
        exact closed_all val
      · exact lookupFields_closed rest key v h

theorem lookup_closed (j : Json) (key : String) (v : Json)
    (h : lookup j key = some v) : closed v := by
  cases j with
  | obj kvs => exact lookupFields_closed kvs key v h
  | null => simp [lookup] at h
  | bool _ => simp [lookup] at h
  | int _ => simp [lookup] at h
  | str _ => simp [lookup] at h
  | arr _ => simp [lookup] at h

theorem indexList_closed : (xs : Jsons) → (i : Nat) → (v : Json) →
    indexList xs i = some v → closed v
  | .nil, _, _, h => by simp [indexList] at h
  | .cons x _, 0, v, h => by
      simp [indexList] at h
      cases h
      exact closed_all x
  | .cons _ rest, n + 1, v, h => by
      simp [indexList] at h
      exact indexList_closed rest n v h

theorem index_closed (j : Json) (i : Nat) (v : Json)
    (h : index j i = some v) : closed v := by
  cases j with
  | arr xs => exact indexList_closed xs i v h
  | null => simp [index] at h
  | bool _ => simp [index] at h
  | int _ => simp [index] at h
  | str _ => simp [index] at h
  | obj _ => simp [index] at h

/-- Drop every field of this key, then add one. -/
def dropKey : Fields → String → Fields
  | .nil, _ => .nil
  | .cons k v rest, key =>
      if k == key then dropKey rest key else .cons k v (dropKey rest key)

def write : Json → String → Json → Json
  | .obj kvs, key, v => .obj (.cons key v (dropKey kvs key))
  | other, _, _ => other

theorem dropKey_closed : (kvs : Fields) → (key : String) → closedFields kvs →
    closedFields (dropKey kvs key)
  | .nil, _, _ => by simp [dropKey, closedFields]
  | .cons k v rest, key, h => by
      simp [dropKey, closedFields] at h ⊢
      split
      · exact dropKey_closed rest key h.2
      · exact ⟨h.1, dropKey_closed rest key h.2⟩

theorem write_closed (j : Json) (key : String) (v : Json)
    (hj : closed j) (hv : closed v) : closed (write j key v) := by
  cases j with
  | obj kvs =>
      simp [write, closed, closedFields]
      exact ⟨hv, dropKey_closed kvs key hj⟩
  | null => exact hj
  | bool _ => exact hj
  | int _ => exact hj
  | str _ => exact hj
  | arr _ => exact hj

#print axioms closed_all
#print axioms lookup_closed
#print axioms index_closed
#print axioms write_closed

end WireAlgebra
