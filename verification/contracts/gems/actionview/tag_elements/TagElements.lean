/- What an element of the tag builder asks of the value of an attribute,
   for every application.

   A way is what one run of the builder calls on the value. A run comes
   back where the value answers each call of its way, and which way it
   takes depends on the key, on `escape:`, and on the value. Every way
   calls only methods that every object answers, so every run comes back
   for every object (`takes_every_object`). That claim is what the gem
   says of a parameter that is only handed to an element, whatever else
   the element is handed.

   `one_more_ask_breaks_it` shows that the condition cannot be dropped: a
   way that asks for one method that some object lacks does not come back
   for that object. Ruby decodes the observations of one run. -/
namespace Sigfactory.TagElements

/-- A method that a way calls. -/
inductive Ask where
  | isNil
  | isA
  | present
  | toS
  | toJson
  | other (name : Nat)
  deriving DecidableEq

/-- What every object answers in an application with Active Support. -/
def Ask.everyone : Ask → Bool
  | .other _ => false
  | _ => true

/-- A value by what it answers. -/
abbrev Value := Ask → Bool

def Value.isObject (value : Value) : Prop := ∀ ask, ask.everyone = true → value ask = true

abbrev Way := List Ask

def comesBack (way : Way) (value : Value) : Bool := way.all value

/-- No way asks for a method that some object lacks. -/
def asksEveryone (ways : List Way) : Bool := ways.all fun way => way.all Ask.everyone

theorem takes_every_object (ways : List Way) (h : asksEveryone ways = true) (value : Value) (object : value.isObject) :
    ∀ way ∈ ways, comesBack way value = true := by
  intro way found
  simp only [asksEveryone, List.all_eq_true] at h
  simp only [comesBack, List.all_eq_true]
  exact fun ask asked => object ask (h way found ask asked)

/-- A value that is handed to several places, as each value of a splat is,
    is taken where the ways of all the places ask everyone. -/
theorem takes_at_every_place (places : List (List Way)) (h : places.all asksEveryone = true) (value : Value) (object : value.isObject) :
    ∀ ways ∈ places, ∀ way ∈ ways, comesBack way value = true := by
  intro ways found
  simp only [List.all_eq_true] at h
  exact takes_every_object ways (h ways found) value object

theorem one_more_ask_breaks_it :
    ∃ value : Value, value.isObject ∧ comesBack [.isNil, .other 0] value = false :=
  ⟨Ask.everyone, fun _ h => h, rfl⟩

/-- The kinds of attribute that the conformance hands a value to. -/
inductive Place where
  | title
  | class
  | listedClass
  | hashClass
  | data
  | underData
  | aria
  | underAria
  | unescaped
  | escape
  deriving DecidableEq

/-- The way of an object that is no Array, Hash, or text to each place. -/
def Place.way : Place → Way
  | .title => [.isNil, .toS]
  | .class => [.isNil, .toS]
  | .listedClass => [.present, .toS]
  | .hashClass => []
  | .data => [.isA, .isNil, .toS]
  | .underData => [.isNil, .isA, .toJson]
  | .aria => [.isA, .isNil, .toS]
  | .underAria => [.isNil, .toS]
  | .unescaped => [.isNil, .toS]
  | .escape => []

def Place.all : List Place :=
  [.title, .class, .listedClass, .hashClass, .data, .underData, .aria, .underAria, .unescaped, .escape]

theorem every_place_takes_every_object (place : Place) (value : Value) (object : value.isObject) :
    comesBack place.way value = true :=
  takes_every_object [place.way] (by cases place <;> rfl) value object _ (List.mem_singleton.mpr rfl)

/-- The values the conformance hands over: an object with only what every
    object has, nil, and an object with not even that. -/
inductive Given where
  | plain
  | empty
  | bare
  deriving DecidableEq

def Given.value : Given → Value
  | .plain => Ask.everyone
  | .empty => Ask.everyone
  | .bare => fun _ => false

/-- Whether a call came back as the model says, and called to_s where its
    way does. nil keeps no note of a call. -/
def agreesOne : Place × Given × Bool × Bool → Bool
  | (place, given, back, wrote) =>
    back == comesBack place.way given.value && wrote == (given == .plain && place.way.contains .toS)

/-- Each place was tried with each value, and each call agrees. -/
def agrees (seen : List (Place × Given × Bool × Bool)) : Bool :=
  (Place.all.all fun place => [Given.plain, .empty, .bare].all fun given => seen.any fun row => row.1 == place && row.2.1 == given) &&
    seen.all agreesOne

theorem agrees_sound (seen : List (Place × Given × Bool × Bool)) (h : agrees seen = true) :
    ∀ row ∈ seen, row.2.1 = .plain → row.2.2.1 = true := by
  intro row found plain
  simp only [agrees, Bool.and_eq_true, List.all_eq_true (l := seen)] at h
  have one := h.2 row found
  obtain ⟨place, given, back, wrote⟩ := row
  simp only at plain
  subst plain
  simp only [agreesOne, Bool.and_eq_true, beq_iff_eq] at one
  rw [one.1]
  exact every_place_takes_every_object place _ (fun _ object => object)

end Sigfactory.TagElements
