namespace Ordered

variable {Slot Value Tag Key : Type}

-- A slot denotes an evaluated operand, possibly used more than once.
theorem arrayOrder (slots : List Slot) (read : Slot → Value) (tag : Value → Tag)
    (predict : Slot → Tag) (correct : ∀ s, predict s = tag (read s)) :
    slots.map predict = (slots.map read).map tag := by
  simp [List.map_map, Function.comp_def, funext correct]

abbrev Table (K V : Type) := K → Option V

def write [DecidableEq Key] (table : Table Key Value) (entry : Key × Value) :
    Table Key Value :=
  fun key => if key = entry.1 then some entry.2 else table key

theorem overwrite [DecidableEq Key] (table : Table Key Value) (k : Key) (x y : Value) :
    write (write table (k, x)) (k, y) = write table (k, y) := by
  funext key
  by_cases h : key = k <;> simp [write, h]

-- Evaluation effects are already complete. Both folds use the same
-- stable key identities and process entries in insertion order.
theorem hashOrder [DecidableEq Key] (entries : List (Key × Value))
    (tag : Value → Tag) (values : Table Key Value) (tags : Table Key Tag)
    (agree : ∀ k, tags k = (values k).map tag) :
    ∀ k, ((entries.map (fun p => (p.1, tag p.2))).foldl write tags) k =
      ((entries.foldl write values) k).map tag := by
  induction entries generalizing values tags with
  | nil => exact agree
  | cons entry rest ih =>
    simp only [List.map_cons, List.foldl_cons]
    apply ih
    intro k
    by_cases h : k = entry.1 <;> simp [write, h, agree]

-- Knowing the class of a key is not enough to choose a collision policy.
example : let empty : Table Nat Bool := fun _ => none
    write (write empty (0, true)) (0, false) 0 ≠
    write (write empty (0, true)) (1, false) 0 := by decide

end Ordered
