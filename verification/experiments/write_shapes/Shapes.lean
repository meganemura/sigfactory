import Std

namespace WriteShapes

-- Only the second child is inspected. Missing and nil share one case.
inductive Slot where
  | nilValue
  | ast
  | otherTruthy
  | falseValue
deriving DecidableEq

open Slot

def safe (x : Slot) := x = nilValue ∨ x = ast

def select (op logical : Bool) (child parentChild : Slot) : Slot :=
  if op then ast
  else match child with
    | ast => ast
    | otherTruthy => otherTruthy
    | _ => if logical then parentChild else nilValue

-- A parent matters only after a falsey child, and only for ||= or &&=.
theorem exact_domain (op logical : Bool) (child parentChild : Slot) :
    safe (select op logical child parentChild) ↔
      op = true ∨ child = ast ∨
      ((child = nilValue ∨ child = falseValue) ∧
        (logical = false ∨ safe parentChild)) := by
  cases op <;> cases logical <;> cases child <;> simp [safe, select]

theorem assignment (op logical : Bool) (child parentChild : Slot)
    (direct : op = false → safe child)
    (fallback : op = false → child = nilValue → logical = true → safe parentChild) :
    safe (select op logical child parentChild) := by
  rw [exact_domain]
  cases op with
  | true => simp
  | false =>
    rcases direct rfl with h | h
    · cases logical with
      | false => simp [h]
      | true => simp [h, fallback rfl h rfl]
    · simp [h]

-- A target starts with only a name. Ordinary assignment appends a node.
-- Logical assignment keeps the expression on the parent. An operator
-- assignment has a symbol in slot two and is itself the expression.
inductive Form where
  | target
  | ordinary
  | logicalTarget
  | operatorWrite

def fromForm : Form → Slot
  | .target => select false false nilValue nilValue
  | .ordinary => select false false ast nilValue
  | .logicalTarget => select false true nilValue ast
  | .operatorWrite => select true false otherTruthy nilValue

theorem forms (f : Form) : safe (fromForm f) := by
  cases f <;> simp [safe, fromForm, select]

example : ¬ safe (select false false otherTruthy nilValue) := by
  simp [safe, select]

end WriteShapes
