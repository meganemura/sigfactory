namespace LookupOwners

variable {Owner Body S : Type}

-- Fix the method name. A row supplies its optional definition at one owner.
def lookup (table : Owner → Option Body) : List Owner → Option Body
  | [] => none
  | o :: rest =>
    match table o with
    | some b => some b
    | none => lookup table rest

theorem outside (a b : Owner → Option Body) (path : List Owner)
    (agree : ∀ o ∈ path, a o = b o) :
    lookup a path = lookup b path := by
  induction path with
  | nil => rfl
  | cons o rest ih =>
    simp only [lookup, agree o (by simp), ih (fun x hx => agree x (by simp [hx]))]

-- A successful first hit also makes every later owner irrelevant.
theorem first_hit (table : Owner → Option Body) (prior later : List Owner)
    (owner : Owner) (body : Body)
    (absent : ∀ o ∈ prior, table o = none)
    (hit : table owner = some body) :
    lookup table (prior ++ owner :: later) = some body := by
  induction prior with
  | nil => simp [lookup, hit]
  | cons o rest ih =>
    simp [lookup, absent o (by simp), ih (fun x hx => absent x (by simp [hx]))]

-- A body represents the effects of the complete call, including callbacks.
-- None has a separate interpretation for unresolved dispatch.
theorem covered (table : Owner → Option Body) (paths : List (List Owner))
    (run : Option Body → S → S) (I : S → Prop)
    (checked : ∀ path ∈ paths, ∀ s, I s → I (run (lookup table path) s))
    (actual : Owner → Option Body) (path : List Owner)
    (possible : path ∈ paths) (agree : ∀ o ∈ path, table o = actual o)
    (s : S) (hs : I s) : I (run (lookup actual path) s) := by
  rw [← outside table actual path agree]
  exact checked path possible s hs

-- The same collection of bodies can place different ones on the path.
def left (o : Bool) := some o
def right (o : Bool) := some (!o)

example : (∀ b, (∃ o, left o = some b) ↔ (∃ o, right o = some b)) ∧
    lookup left [true] ≠ lookup right [true] := by decide

end LookupOwners
