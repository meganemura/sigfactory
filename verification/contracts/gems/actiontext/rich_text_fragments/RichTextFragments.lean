/- What every way to a fragment of rich text gives, for every value.

   `wrap` gives back a value that is a fragment and makes one of any other.
   `update` makes a fragment of the copy that its block changed, and
   `replace` is an `update`. A content gets its fragment from `wrap`, or
   from a list of steps that each end with an `update`. So whatever a call
   starts from, the last step makes or checks a fragment. A step that
   raises gives no value. Ruby decodes the classes that one run saw. -/
namespace Sigfactory.RichTextFragments

/-- A value: a fragment that holds some source, or anything else. -/
inductive Value (Source : Type) where
  | fragment (source : Source)
  | other (source : Source)

def Value.isFragment {Source : Type} : Value Source → Bool
  | .fragment _ => true
  | .other _ => false

/-- `Fragment.wrap`: `read` makes a source of a value that is no fragment, or raises. -/
def wrap {Source : Type} (read : Source → Option Source) : Value Source → Option (Value Source)
  | .fragment source => some (.fragment source)
  | .other source => (read source).map .fragment

/-- `Fragment#update`: the block changes a copy of the source, or raises. -/
def update {Source : Type} (block : Source → Option Source) (source : Source) : Option (Value Source) := (block source).map .fragment

/-- One step of a content's canonical form: `Fragment.wrap(content).update { ... }`. -/
def step {Source : Type} (read block : Source → Option Source) (start : Value Source) : Option (Value Source) :=
  match wrap read start with
  | some (.fragment source) => update block source
  | _ => none

/-- `Content#initialize` with its canonical form: each step takes what the one before it gave. -/
def canonical {Source : Type} (read : Source → Option Source) (blocks : List (Source → Option Source)) (start : Value Source) : Option (Value Source) :=
  blocks.foldl (fun held block => held.bind (step read block)) (some start)

theorem wrap_gives_a_fragment {Source : Type} (read : Source → Option Source) (start value : Value Source) (gives : wrap read start = some value) :
    value.isFragment = true := by
  cases start with
  | fragment source => simp only [wrap, Option.some.injEq] at gives; subst gives; rfl
  | other source =>
    simp only [wrap, Option.map_eq_some_iff] at gives
    obtain ⟨_, _, rfl⟩ := gives
    rfl

theorem update_gives_a_fragment {Source : Type} (block : Source → Option Source) (source : Source) (value : Value Source)
    (gives : update block source = some value) : value.isFragment = true := by
  simp only [update, Option.map_eq_some_iff] at gives
  obtain ⟨_, _, rfl⟩ := gives
  rfl

theorem step_gives_a_fragment {Source : Type} (read block : Source → Option Source) (start value : Value Source) (gives : step read block start = some value) :
    value.isFragment = true := by
  unfold step at gives
  split at gives
  · exact update_gives_a_fragment block _ value gives
  · simp at gives

/-- With one step or more, a content's fragment is a fragment, whatever the content was start. -/
theorem canonical_gives_a_fragment {Source : Type} (read : Source → Option Source) (blocks : List (Source → Option Source)) (last : Source → Option Source)
    (start value : Value Source) (gives : canonical read (blocks ++ [last]) start = some value) : value.isFragment = true := by
  simp only [canonical, List.foldl_append, List.foldl_cons, List.foldl_nil, Option.bind_eq_some_iff] at gives
  obtain ⟨held, _, stepped⟩ := gives
  exact step_gives_a_fragment read last held value stepped

/-- The classes that the conformance saw. -/
def agrees (seen : List String) : Bool := seen == ["ActionText::Fragment"]

end Sigfactory.RichTextFragments
