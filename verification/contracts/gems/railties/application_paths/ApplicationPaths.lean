/- What `Rails.root` and `Rails.public_path` give for every sequence of
   writes of the root.

   A configuration holds the root it was made with, and `root=` puts a new
   Pathname there or raises, which leaves the old value. So the reader gives
   a Pathname as long as the value the configuration was made with is one,
   and `find_root` gives one or raises. A configuration that code makes with
   no root is the row that shows why that first value matters. -/
namespace Sigfactory.ApplicationPaths

inductive Value where
  | pathname | text | nothing | other
  deriving DecidableEq

/-- What `Pathname.new(value).expand_path` gives, none where it raises. -/
def coerced : Value → Option Value
  | .pathname => some .pathname
  | .text => some .pathname
  | .nothing => none
  | .other => none

/-- `root=`: a write that raises leaves the value that was there. -/
def write (held value : Value) : Value := (coerced value).getD held

/-- The reader after any list of writes. -/
def root (made : Value) (writes : List Value) : Value := writes.foldl write made

theorem a_write_keeps_a_pathname (value : Value) : write .pathname value = .pathname := by
  cases value <;> rfl

/-- The root is a Pathname after any writes, where the configuration was
    made with one. -/
theorem the_root_is_a_pathname (writes : List Value) : root .pathname writes = .pathname := by
  exact List.foldlRecOn (motive := (· = Value.pathname)) writes write rfl
    (fun _ same value _ => by rw [same, a_write_keeps_a_pathname])

/-- Made with nothing and never written, it gives nil. -/
theorem made_by_hand_it_gives_nil : root .nothing [] = .nothing := rfl

/-- `public_path` makes its value anew at each read, so what it gives is a
    Pathname whenever it returns. -/
theorem the_public_path_is_a_pathname (first given : Value) (h : coerced first = some given) : given = .pathname := by
  cases first <;> simp_all [coerced]

/-- The checker `certify` asks. -/
def agrees (classes : List String) (refused : Bool) (byHand : String) : Bool :=
  classes.length == 5 && classes.all (· == "Pathname") && refused && byHand == "NilClass"

theorem agrees_sound (classes : List String) (refused : Bool) (byHand : String) (h : agrees classes refused byHand = true) :
    (∀ name ∈ classes, name = "Pathname") ∧ refused = true ∧ byHand = "NilClass" := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact ⟨h.1.1.2, h.1.2, h.2⟩

end Sigfactory.ApplicationPaths
