import LocalInput
import Branch

namespace MethodInput
open CallerInput OwnedDispatch Lookup

inductive Kind where
  | text | integer
  deriving DecidableEq

structure Values where
  has : Kind → Nat → Prop
  string : String → Nat
  int : Int → Nat
  stringOk : ∀ s, has .text (string s)
  intOk : ∀ n, has .integer (int n)

-- A normal result slice. Keys identify indexed definitions in one snapshot.
inductive Body where
  | localFlow (p : LocalInput.Flow)
  | choice (left right : Body)
  | call (key : Nat) (callee : Body)
  | text (parts : Nat)
  | redirect (targetStatus optionsStatus : Bool)

-- Explicit Rack conversion is deliberately unconstrained. Ruby setter
-- syntax returns its RHS regardless of the status= method's return.
def assign (rhs _setterResult : Nat) := rhs

def redirectResult (v : Values) (a b : Bool) (fromTarget fromOptions setter : Nat) :=
  assign (if a then fromTarget else if b then fromOptions else v.int 302) setter

inductive Returns (v : Values) : Body → Nat → Prop where
  | leaf {p obj} (h : LocalInput.Reaches (v.has .text) p obj) : Returns v (.localFlow p) obj
  | left {a obj} (b) (h : Returns v a obj) : Returns v (.choice a b) obj
  | right {b obj} (a) (h : Returns v b obj) : Returns v (.choice a b) obj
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
