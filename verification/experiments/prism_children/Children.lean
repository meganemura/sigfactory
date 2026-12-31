namespace PrismChildren

inductive Field (α : Type) where
  | required (child : α)
  | optional (child : Option α)
  | many (children : List α)

variable {α : Type}

-- A missing optional child has a position in the unfiltered child list.
def slots : Field α → List (Option α)
  | .required x => [some x]
  | .optional x => [x]
  | .many xs => xs.map some

-- Model a fresh array built by appending present children in field order.
def add (acc : List α) : Field α → List α
  | .required x => acc ++ [x]
  | .optional none => acc
  | .optional (some x) => acc ++ [x]
  | .many xs => acc ++ xs

theorem add_slots (acc : List α) (f : Field α) :
    add acc f = acc ++ (slots f).filterMap id := by
  cases f with
  | required => rfl
  | optional x => cases x <;> simp [slots, add]
  | many xs => simp [slots, add, List.filterMap_map, Function.comp_def]

theorem ordered (fs : List (Field α)) (acc : List α) :
    fs.foldl add acc = acc ++ (fs.flatMap slots).filterMap id := by
  induction fs generalizing acc with
  | nil => simp
  | cons f fs ih => simp [ih, add_slots, List.filterMap_append, List.append_assoc]

end PrismChildren
