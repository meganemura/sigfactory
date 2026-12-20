import Lifetime

namespace Branch
open Constructor Fields Lifetime

-- Specialize the TailCall interpolation model to numeric field slots.
-- A hole denotes the observed conversion to text, indexed by position.
-- Missing observations represent a failure and short-circuit dispatch.
inductive Part where
  | text (s : String)
  | hole (name : Nat)

abbrev Observe := Nat → Nat → Option String

def interpolate (observe : Observe) (i : Nat) : List Part → Option String
  | [] => some ""
  | .text s :: rest => (interpolate observe (i+1) rest).map (s ++ ·)
  | .hole name :: rest => do
    let s ← observe i name
    let suffix ← interpolate observe (i+1) rest
    pure (s ++ suffix)

-- Left-to-right construction with a growing buffer.
def build (obs : Observe) (i : Nat) (buf : String) : List Part → Option String
  | [] => some buf
  | .text s :: rest => build obs (i+1) (buf ++ s) rest
  | .hole name :: rest => do
    let s ← obs i name
    build obs (i+1) (buf ++ s) rest

theorem build_eq (obs : Observe) (parts : List Part) (i : Nat) (buf : String) :
    build obs i buf parts = (interpolate obs i parts).map (buf ++ ·) := by
  induction parts generalizing i buf with
  | nil => simp [build, interpolate]
  | cons p ps ih =>
    cases p with
    | text s => simp [build, interpolate, ih, Function.comp_def, String.append_assoc]
    | hole name =>
      cases h : obs i name <;> cases k : interpolate obs (i+1) ps <;>
        simp [build, interpolate, h, ih, k, String.append_assoc]

def nullable : Ty := ⟨.str, [.nil]⟩

def observe (classify : Nat → Tag) (text : Nat → String) (state : Env) : Observe :=
  fun _ slot => match tag classify (state slot) with
    | .str => some (text (state slot))
    | .nil => some ""
    | _ => none

theorem renders {c : Nat → Tag} {state : Env} {slot : Nat}
    (h : tag c (state slot) ∈ nullable.tags) (text : Nat → String) (i : Nat) :
    ∃ s, observe c text state i slot = some s := by
  simp [nullable, Ty.tags] at h
  rcases h with h | h <;> simp [observe, h]

-- Normal Unicode path for /[^a-zA-Z0-9_]/ with literal replacement "-".
def replace (c : Char) : Char :=
  if c.isAlphanum || c == '_' then c else '-'

def sanitize (s : String) := s.map replace

inductive Value where
  | string (s : String)
  | nil
  deriving BEq

def gsub : Value → Option Value
  | .string s => some (.string (sanitize s))
  | .nil => none

def evaluate (obs : Observe) (u p : Nat) : Option Value := do
  let s ← build obs 0 "" [.hole u, .text "-update-docs-", .hole p, .text "-for-pr"]
  gsub (.string s)

theorem from_new {body : List Copy} {u p x y : Nat} {sites : List Access}
    (user : Stable body u x nullable nullable sites)
    (path : Stable body p y nullable nullable sites)
    (c : Nat → Tag) (args state : Env) (trace : List (Access × Nat))
    (text : Nat → String)
    (hx : tag c (args x) ∈ nullable.tags) (hy : tag c (args y) ∈ nullable.tags)
    (covered : Covered sites trace) :
    let final := replay trace (run args body state)
    ∃ s, evaluate (observe c text final) u p = some (.string s) := by
  obtain ⟨a, ha⟩ := renders (user c args state trace hx covered).2 text 0
  obtain ⟨b, hb⟩ := renders (path c args state trace hy covered).2 text 2
  simp [evaluate, build_eq, interpolate, ha, hb, gsub]

-- Required keywords have distinct local slots. Allocate an empty field
-- store (token 0 is nil) and install the two supplied references.
def bind (x y username docPath : Nat) : Env :=
  fun k => if k = x then username else if k = y then docPath else 0

theorem constructed {body : List Copy} {u p x y : Nat} {sites : List Access}
    (user : Stable body u x nullable nullable sites)
    (path : Stable body p y nullable nullable sites)
    (distinct : x ≠ y)
    (c : Nat → Tag) (username docPath : Nat) (trace : List (Access × Nat))
    (text : Nat → String)
    (hx : tag c username ∈ nullable.tags) (hy : tag c docPath ∈ nullable.tags)
    (covered : Covered sites trace) :
    let fresh := run (bind x y username docPath) body (fun _ => 0)
    ∃ s, evaluate (observe c text (replay trace fresh)) u p = some (.string s) := by
  apply from_new user path c (bind x y username docPath) (fun _ => 0) trace text
  · simpa [bind] using hx
  · simpa [bind, Ne.symm distinct] using hy
  · exact covered

#print axioms constructed
end Branch
