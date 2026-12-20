import Constructor

namespace Fields
open Constructor

-- Separate local and field namespaces. A token denotes an object reference.
abbrev Env := Nat → Nat
abbrev Copy := Nat × Nat  -- field, local

def run (args : Env) : List Copy → Env → Env
  | [], state => state
  | (dst, src) :: tail, state =>
    run args tail (fun k => if k = dst then args src else state k)

-- Compute provenance without knowing any of the values.
def origin (field : Nat) : List Copy → Option Nat
  | [] => none
  | (dst, src) :: tail =>
    (origin field tail).or (if field = dst then some src else none)

theorem last_write (args : Env) (field : Nat) (body : List Copy) (state : Env) :
    run args body state field =
      match origin field body with
      | none => state field
      | some src => args src := by
  induction body generalizing state with
  | nil => rfl
  | cons pair tail ih =>
    obtain ⟨dst, src⟩ := pair
    rw [run, ih, origin]
    cases origin field tail <;> by_cases h : field = dst <;> simp [h, Option.or]

def valid (body : List Copy) (field src : Nat) (input output : Ty) :=
  origin field body == some src && subset input output

def Stored (body : List Copy) (field src : Nat) (input output : Ty) : Prop :=
  ∀ classify args state, tag classify (args src) ∈ input.tags →
    run args body state field = args src ∧
    tag classify (run args body state field) ∈ output.tags

theorem preserves {body : List Copy} {field src : Nat} {input output : Ty}
    (ok : valid body field src input output = true) :
    Stored body field src input output := by
  simp only [valid, Bool.and_eq_true, beq_iff_eq, subset_iff] at ok
  intro classify args state h
  rw [last_write, ok.1]
  exact ⟨rfl, ok.2 _ h⟩

#print axioms preserves
end Fields
