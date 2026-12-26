/- The protected point is immediately after raise(TypeError) unless T === x.
A failing test must prevent arrival there, including via rescue. The
predicate must describe the intended class and the value must be the
same one that was checked. Nothing here proves that rejecting a caller
preserves application behavior. -/
namespace Sigfactory.EntryGuards

variable {α : Type}

def passes (test : α → Bool) (nullable : Bool) : Option α → Bool
  | none => nullable
  | some x => test x

def accepts (wanted : α → Prop) (nullable : Bool) : Option α → Prop
  | none => nullable = true
  | some x => wanted x

theorem entry {test : α → Bool} {wanted : α → Prop} {nullable : Bool}
    (honest : ∀ x, test x = true → wanted x)
    (value : Option α) (arrived : passes test nullable value = true) :
    accepts wanted nullable value := by
  cases value with
  | none => exact arrived
  | some x => exact honest x arrived

theorem missing (test : α → Bool) :
    passes test false none = false ∧ passes test true none = true := ⟨rfl, rfl⟩

-- Cover all entries and both cache paths. An unchecked path still
-- needs the old premise. Reassignment requires a new proof at the use.
theorem atUse {test : α → Bool} {wanted : α → Prop} {nullable : Bool}
    (honest : ∀ x, test x = true → wanted x)
    (checked used : Option α)
    (route : (passes test nullable checked = true ∧ used = checked) ∨
      accepts wanted nullable used) : accepts wanted nullable used := by
  rcases route with ⟨h, rfl⟩ | h
  · exact entry honest _ h
  · exact h

-- Array === xs establishes the container only. all? must inspect the
-- actual elements. Freezing that same array fixes the sequence of
-- references, while properties of the referenced objects may change.
theorem elements {test : α → Bool} {wanted : α → Prop}
    (honest : ∀ x, test x = true → wanted x)
    (xs : List α) (ok : xs.all test = true) :
    ∀ x ∈ xs, wanted x :=
  fun x mem => honest x (List.all_eq_true.mp ok x mem)

theorem later {test : α → Bool} {wanted now : α → Prop}
    (honest : ∀ x, test x = true → wanted x)
    (xs ys : List α) (ok : xs.all test = true)
    (stable : ∀ x ∈ xs, wanted x → now x)
    (writes : ∀ y ∈ ys, y ∉ xs → now y) :
    ∀ y ∈ ys, now y := by
  intro y mem
  by_cases old : y ∈ xs
  · exact stable y old (elements honest xs ok y old)
  · exact writes y mem old

theorem frozen {test : α → Bool} {wanted now : α → Prop}
    (honest : ∀ x, test x = true → wanted x)
    (xs ys : List α) (ok : xs.all test = true)
    (stable : ∀ x ∈ xs, wanted x → now x) (same : ys = xs) :
    ∀ y ∈ ys, now y :=
  later honest xs ys ok stable (by subst ys; exact fun _ h no => absurd h no)

theorem badAppend : [true].all id = true ∧ ([true] ++ [false]).all id = false :=
  ⟨rfl, rfl⟩

theorem shallow : ∃ xs : List Nat, xs.all (fun i => i == 0) = true ∧
    xs.all (fun i => i == 1) = false := ⟨[0], rfl, rfl⟩

-- Equal class observations cannot distinguish construction histories,
-- authentication at a later time, or changes to method dispatch.
theorem sameClass : ∃ a b : Bool × Bool, a.1 = true ∧ b.1 = true ∧ a.2 ≠ b.2 :=
  ⟨(true, true), (true, false), rfl, rfl, by decide⟩

#print axioms entry
#print axioms missing
#print axioms atUse
#print axioms elements
#print axioms later
#print axioms frozen
#print axioms badAppend
#print axioms shallow
#print axioms sameClass
end Sigfactory.EntryGuards
