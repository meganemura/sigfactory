import GeneratedDelegation

namespace Sigfactory.DelegationTemplate
open GeneratedDelegation

-- Template variables stand for the captured selector and the three
-- pieces of the caller packet. Their runtime identities are external.
inductive Slot where
  | selector | positionals | keywords | block | other
  deriving DecidableEq

inductive Body where
  | named (decl call : Slot)
  | reflective (decl call args keys blk : Slot)

def check : Body → Bool
  | .named decl call => decl == .selector && call == .selector
  | .reflective decl call args keys blk =>
    decl == .selector && call == .selector && args == .positionals &&
      keys == .keywords && blk == .block

def phase : Body → Phase
  | .named .. => .named
  | .reflective .. => .reflective

-- Symbolic forwarding before Ruby performs parameter binding.
structure Frame where
  name : String
  args : List Nat
  keys : List (String × Nat)
  block : Option Nat

inductive Value where
  | symbol (name : String)
  | args (xs : List Nat)
  | keys (xs : List (String × Nat))
  | closure (id : Option Nat)
  | unknown

def read (f : Frame) : Slot → Value
  | .selector => .symbol f.name
  | .positionals => .args f.args
  | .keywords => .keys f.keys
  | .block => .closure f.block
  | .other => .unknown

def deliver (f : Frame) : Body → Option Frame
  | .named decl call => do
    let .symbol name := read f decl | none
    let .symbol target := read f call | none
    if name = f.name then some {f with name := target} else none
  | .reflective decl call args keys blk => do
    let .symbol name := read f decl | none
    let .symbol target := read f call | none
    let .args xs := read f args | none
    let .keys ks := read f keys | none
    let .closure b := read f blk | none
    if name = f.name then some ⟨target,xs,ks,b⟩ else none

theorem preserves (body : Body) (ok : check body = true) (f : Frame) :
    deliver f body = some f := by
  cases body <;> simp [check] at ok <;> rcases ok with ⟨h, h'⟩ <;> simp_all [deliver, read]

def accept (p : Pins) (s : State) (body : Body) :=
  check body && GeneratedDelegation.check p {s with phase := phase body}

theorem sound (p s body) (h : accept p s body = true) (f : Frame) :
    deliver f body = some f ∧ valid p {s with phase := phase body} :=
  ⟨preserves body (Bool.and_eq_true_iff.mp h).1 f,
    (GeneratedDelegation.exact _ _).mp (Bool.and_eq_true_iff.mp h).2⟩

#print axioms sound
end Sigfactory.DelegationTemplate
