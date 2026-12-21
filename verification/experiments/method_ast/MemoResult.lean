import Truthiness

namespace MemoResult
open Truthiness

inductive Arm where
  | null | yes | no | int | str | named (model : Nat) | other
  deriving DecidableEq

def tag : Value → Arm
  | .nil => .null
  | .trueValue => .yes
  | .falseValue => .no
  | .number _ => .int
  | .text _ => .str
  | .record m _ => .named m
  | _ => .other

def kept (a : Arm) := a != .null && a != .no

def accepts (old rhs emitted : List Arm) :=
  ((old.filter kept) ++ rhs).all (fun a => emitted.contains a)

-- The old slot can be absent even if every observed write was non-nil.
theorem sound (old rhs emitted : List Arm) (checked : accepts old rhs emitted = true)
    (x : Value) (f : Unit → Value)
    (prior : x = .nil ∨ tag x ∈ old)
    (write : truth x = false → tag (f ()) ∈ rhs) :
    tag (orElse x f) ∈ emitted := by
  simp only [accepts, List.all_eq_true, List.contains_iff] at checked
  apply checked
  cases h : truth x with
  | false => exact List.mem_append_right _ (by simpa [orElse, h] using write h)
  | true =>
    apply List.mem_append_left
    rw [orElse, if_pos h, List.mem_filter]
    constructor
    · exact prior.resolve_left (by intro hx; subst x; contradiction)
    · cases x <;> simp_all [truth, tag, kept]

example : accepts [.int, .str] [.str] [.str] = false := by decide
example : accepts [.yes, .no] [.no] [.yes] = false := by decide
#print axioms sound
end MemoResult
