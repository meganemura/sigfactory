/- What `combined_fragment_cache_key` gives, for every key.

   The body builds a list of four parts, opens the parts that are lists by
   one level, takes the nils away, and gives that same list. So the result
   is a list for every key, and only its elements depend on the key. -/
namespace Sigfactory.FragmentKeys

/-- A part of the list: nil, a list, or another value. -/
inductive Part (V : Type) where
  | nothing
  | many (parts : List (Option V))
  | one (value : V)

variable {V : Type}

/-- `flatten!(1)` on one part. -/
def opened : Part V → List (Option V)
  | .nothing => [none]
  | .many parts => parts
  | .one value => [some value]

/-- The whole body: the parts opened by one level, without the nils. -/
def key (views : V) (version : Part V) (head : List (Option V)) (tail : Part V) : List V :=
  ([Part.one views, version, .many head, tail].flatMap opened).filterMap id

/-- The key always begins with `:views`, so it is never empty. -/
theorem it_begins_with_views (views : V) (version : Part V) (head : List (Option V)) (tail : Part V) :
    (key views version head tail).head? = some views := by
  simp [key, opened]

/-- A nil key adds nothing, and does not make the whole key nil. -/
theorem a_nil_key_adds_nothing (views : V) (head : List (Option V)) :
    key views .nothing head .nothing = views :: head.filterMap id := by
  simp [key, opened]

/-- The sizes of the four keys that the conformance asks for, in a class
    with one prefix and with no version set. -/
def sizes : List Nat :=
  [Part.one 1, .many [some 1, some 2], .nothing, .one 1].map (fun tail => (key 0 .nothing [some 9] tail).length)

def agrees (classes : List String) (seen : List Nat) : Bool :=
  classes.length == sizes.length && classes.all (· == "Array") && seen == sizes

theorem agrees_sound (classes : List String) (seen : List Nat) (h : agrees classes seen = true) :
    (∀ name ∈ classes, name = "Array") ∧ seen = sizes := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact ⟨h.1.2, h.2⟩

end Sigfactory.FragmentKeys
