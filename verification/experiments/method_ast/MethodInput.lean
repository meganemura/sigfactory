import LocalInput
import Branch

namespace MethodInput
open CallerInput OwnedDispatch Lookup

inductive Atom where
  | text | integer | null | boolean (value : Bool) | other
  deriving DecidableEq

structure Kind where
  strings : Bool
  integers : Bool
  nullable : Bool
  booleans : Bool
  deriving DecidableEq

def Kind.text : Kind := ⟨true, false, false, false⟩
def Kind.integer : Kind := ⟨false, true, false, false⟩
def Kind.null : Kind := ⟨false, false, true, false⟩

def Kind.boolean : Kind := ⟨false, false, false, true⟩

def Kind.allows (k : Kind) : Atom → Bool
  | .text => k.strings
  | .integer => k.integers
  | .null => k.nullable
  | .boolean _ => k.booleans
  | .other => false

def Kind.subset (a b : Kind) : Bool :=
  (!a.strings || b.strings) && (!a.integers || b.integers) && (!a.nullable || b.nullable) &&
    (!a.booleans || b.booleans)

structure Values where
  tag : Nat → Atom
  string : String → Nat
  int : Int → Nat
  nilRef : Nat
  stringTag : ∀ s, tag (string s) = .text
  intTag : ∀ n, tag (int n) = .integer
  nilTag : ∀ o, tag o = .null ↔ o = nilRef

def Values.has (v : Values) (k : Kind) (o : Nat) := k.allows (v.tag o) = true

theorem Values.stringOk (v : Values) (s : String) : v.has .text (v.string s) := by
  simp [Values.has, v.stringTag, Kind.allows, Kind.text]

theorem Values.intOk (v : Values) (n : Int) : v.has .integer (v.int n) := by
  simp [Values.has, v.intTag, Kind.allows, Kind.integer]

-- A normal result slice. Keys identify indexed definitions in one snapshot.
inductive Body where
  | null
  | assignment (rhs : Body)
  | number (value : Int)
  | literal (value : Bool)
  | localFlow (p : LocalInput.Flow)
  | choice (left right : Body)
  | fallback (left right : Body)
  | call (key : Nat) (callee : Body)
  | text (parts : Nat)
  | redirect (targetStatus optionsStatus : Bool)

-- Explicit Rack conversion is deliberately unconstrained. Ruby setter
-- syntax returns its RHS regardless of the status= method's return.
def assign (rhs _setterResult : Nat) := rhs

def redirectResult (v : Values) (a b : Bool) (fromTarget fromOptions setter : Nat) :=
  assign (if a then fromTarget else if b then fromOptions else v.int 302) setter

inductive Returns (v : Values) : Body → Nat → Prop where
  | null : Returns v .null v.nilRef
  | assignment {rhs obj} (run : Returns v rhs obj) (effectResult : Nat) :
      Returns v (.assignment rhs) (assign obj effectResult)
  | number (n : Int) : Returns v (.number n) (v.int n)
  | literal {obj value} (tag : v.tag obj = .boolean value) : Returns v (.literal value) obj
  | leaf {p obj} (h : LocalInput.Reaches (v.has .text) p obj) : Returns v (.localFlow p) obj
  | left {a obj} (b) (h : Returns v a obj) : Returns v (.choice a b) obj
  | right {b obj} (a) (h : Returns v b obj) : Returns v (.choice a b) obj
  -- Both nil and false fall through. Retaining bool in the union
  -- overapproximates the surviving true singleton.
  | keep {a obj} (b) (h : Returns v a obj) (live : obj ≠ v.nilRef) (positive : v.tag obj ≠ .boolean false) :
      Returns v (.fallback a b) obj
  | defaultValue {a b obj x} (left : Returns v a x)
      (miss : x = v.nilRef ∨ v.tag x = .boolean false) (rhs : Returns v b obj) :
      Returns v (.fallback a b) obj
  | invoke {key body obj} (dispatch : Evidence) (hit : check dispatch key = true)
      (run : Returns v body obj) : Returns v (.call key body) obj
  | build (obs : Branch.Observe) (parts : List Branch.Part) (s : String)
      (ok : Branch.build obs 0 "" parts = some s) :
      Returns v (.text parts.length) (v.string s)
  | redirect (a b : Bool) (x y setter : Nat) (dispatch : Evidence)
      (hit : check dispatch 7 = true) :
      Returns v (.redirect a b) (redirectResult v a b x y setter)

def Safe (body : Body) (k : Kind) :=
  ∀ (v : Values) (obj : Nat), Returns v body obj → v.has k obj

def Kind.joinDefault (a b : Kind) : Kind :=
  ⟨a.strings || b.strings, a.integers || b.integers, b.nullable, a.booleans || b.booleans⟩

theorem fallbackResult {a b l r} (left : Safe a l) (right : Safe b r) :
    Safe (.fallback a b) (Kind.joinDefault l r) := by
  intro v obj run
  cases run with
  | keep _ h live _ =>
    have ok := left v obj h
    have nn : v.tag obj ≠ .null := mt (v.nilTag obj).mp live
    unfold Values.has at ok ⊢
    cases tag : v.tag obj <;> simp_all [Kind.allows, Kind.joinDefault]
  | defaultValue _ _ h =>
    have ok := right v obj h
    unfold Values.has at ok ⊢
    cases tag : v.tag obj <;> simp_all [Kind.allows, Kind.joinDefault]

-- On normal completion the setter can return an arbitrary object.
-- This proves nothing about a subsequent field read.
theorem assignmentResult {rhs k} (safe : Safe rhs k) : Safe (.assignment rhs) k := by
  intro v obj run
  cases run with
  | assignment h _ => exact safe v _ h

theorem integerResult (n : Int) : Safe (.number n) .integer := by
  intro v obj h
  cases h with
  | number n => exact v.intOk n

theorem boolResult (value : Bool) : Safe (.literal value) .boolean := by
  intro v obj h
  cases h with
  | literal tag => simp [Values.has, tag, Kind.allows, Kind.boolean]

theorem nilResult : Safe .null .null := by
  intro v obj h
  cases h
  simp [Values.has, (v.nilTag v.nilRef).mpr rfl, Kind.allows, Kind.null]

theorem widen (b : Kind) {body a} (proof : Safe body a) (ok : a.subset b = true) :
    Safe body b := by
  intro v obj run
  have h := proof v obj run
  unfold Values.has at h ⊢
  cases tag : v.tag obj <;> simp [tag, Kind.allows, Kind.subset] at h ok ⊢ <;> grind

theorem optionalText (v : Values) (o : Nat) :
    v.has ⟨true, false, true, false⟩ o ↔ v.has .text o ∨ o = v.nilRef := by
  rw [← v.nilTag o]
  unfold Values.has
  cases v.tag o <;> simp [Kind.allows, Kind.text]

example : Kind.subset ⟨true, false, true, false⟩ .text = false := by decide

theorem text (n : Nat) : Safe (.text n) .text := by
  intro v obj h
  cases h with
  | build _ _ s _ => exact v.stringOk s

theorem redirect (a b : Bool) (ok : (a || b) = false) :
    Safe (.redirect a b) .integer := by
  intro v obj h
  cases h with
  | redirect x y setter dispatch hit =>
    cases a <;> cases b <;> first | exact v.intOk 302 | contradiction

example : (true || false) ≠ false := by decide
example : (false || true) ≠ false := by decide

-- Check the type advertised by the report against the synthesized proof.
theorem checkedAs (k : Kind) {body : Body} (proof : Safe body k) : Safe body k := proof

theorem leaf (p : LocalInput.Flow) (ok : LocalInput.known p = true) :
    Safe (.localFlow p) .text := by
  intro v obj h
  cases h with
  | leaf run => exact LocalInput.soundLocal run ok

theorem both {a b : Body} {k : Kind} (l : Safe a k) (r : Safe b k) : Safe (.choice a b) k := by
  intro v obj h
  cases h with
  | left _ run => exact l v obj run
  | right _ run => exact r v obj run

theorem reuse (key : Nat) {body : Body} {k : Kind} (callee : Safe body k) : Safe (.call key body) k := by
  intro v obj h
  cases h with
  | invoke dispatch hit run =>
    exact forwarded (e := ⟨dispatch, obj, obj⟩) (id := key)
      (by simp [acceptsEdge, hit]) (v.has k) (fun _ => callee v obj run)

theorem deliver {body : Body} {k : Kind} (proof : Safe body k) (args : List Argument) (i : Nat)
    (slot : args[i]? = some .result) (v : Values) (obj : Nat) (others : Nat → Nat)
    (run : Returns v body obj) :
    (args.map (value obj others))[i]? = some obj ∧ v.has k obj :=
  ⟨by simp [List.getElem?_map, slot, value], proof v obj run⟩

#print axioms reuse
#print axioms deliver
end MethodInput
