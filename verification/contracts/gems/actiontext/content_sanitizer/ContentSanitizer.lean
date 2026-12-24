/- What `ActionText::ContentHelper.sanitizer` holds, for every order of the
   writes the library makes.

   The class variable starts with the default, a sanitizer of the HTML 4
   vendor. The engine writes it again with a sanitizer of the vendor that the
   configuration names, once Action View loads, which may come before or
   after a read. -/
namespace Sigfactory.ContentSanitizer

inductive Vendor where
  | html4
  | html5

def made : Vendor → String
  | .html4 => "Rails::HTML4::SafeListSanitizer"
  | .html5 => "Rails::HTML5::SafeListSanitizer"

/-- The variable after the writes, the last one first. -/
def held : List Vendor → String
  | [] => made .html4
  | vendor :: _ => made vendor

def typed (name : String) : Prop :=
  name = "Rails::HTML4::SafeListSanitizer" ∨ name = "Rails::HTML5::SafeListSanitizer"

/-- A read gives one of the two classes, wherever it falls among the writes. -/
theorem a_read_gives_one_of_two (writes : List Vendor) : typed (held writes) := by
  cases writes with
  | nil => exact Or.inl rfl
  | cons vendor _ => cases vendor <;> simp [held, made, typed]

/-- The checker `certify` asks: a read before any write, one after the HTML 4
    vendor's, and one after the HTML 5 vendor's. -/
def agrees (classes : List String) : Bool :=
  classes == [held [], held [.html4], held [.html5, .html4]]

theorem agrees_sound (classes : List String) (h : agrees classes = true) : ∀ name ∈ classes, typed name := by
  simp only [agrees, beq_iff_eq] at h
  subst h
  intro name mem
  simp only [List.mem_cons, List.not_mem_nil, or_false] at mem
  rcases mem with rfl | rfl | rfl <;> exact a_read_gives_one_of_two _

end Sigfactory.ContentSanitizer
