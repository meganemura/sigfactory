import MissingRecheck
import ForwardingSite

namespace Sigfactory.GeneratedDelegation
open SendLookup MissingRecheck ForwardingSite Lookup PartialLookup NewBinding

-- The pinned generated definition encodes the selector and forwarding
-- convention. Only the named direct template bypasses public_send.
inductive Phase where
  | missing | named | reflective

structure State where
  phase : Phase
  original : Snapshot
  handler : Snapshot
  send : Snapshot
  target : Snapshot

structure Pins where
  handler : Nat
  named : Nat
  reflective : Nat
  send : Nat
  target : Nat

def pinned (n : Nat) (xs : Snapshot) := classify n xs == .primitive

def check (p : Pins) (s : State) : Bool :=
  pinned p.target s.target && match s.phase with
  | .missing => absent s.original && pinned p.handler s.handler && pinned p.send s.send
  | .named => pinned p.named s.original
  | .reflective => pinned p.reflective s.original && pinned p.send s.send

def resolves (n : Nat) (xs : Snapshot) :=
  ∀ ys, Fits xs ys → resolve ys = some n

def valid (p : Pins) (s : State) : Prop :=
  resolves p.target s.target ∧ match s.phase with
  | .missing => (∀ ys, Fits s.original ys → resolve ys = none) ∧
      resolves p.handler s.handler ∧ resolves p.send s.send
  | .named => resolves p.named s.original
  | .reflective => resolves p.reflective s.original ∧ resolves p.send s.send

theorem exact (p s) : check p s = true ↔ valid p s := by
  cases h : s.phase <;> simp [h, check, valid, pinned, resolves, ← precise, ← noWinner, and_assoc]

-- For every represented invocation, even during the generating call,
-- an unverified route forces retention. Each verified route must obey
-- the packet contract for the pinned target.
def retain (p : Pins) (states : List State) (packet : Packet) (s : Shape) (k : Keywords) :=
  states.isEmpty || !(states.all (check p)) || ForwardingSite.keep packet s k

theorem sound (p states packet s k) (st : State) (seen : st ∈ states)
    (n keys) (contract : valid p st → Delivery packet n keys)
    (entry : Binds s k n keys) : retain p states packet s k = true := by
  by_cases ok : states.all (check p) = true
  · have v := (exact p st).mp (List.all_eq_true.mp ok st seen)
    have h := (ForwardingSite.exact packet s k).mpr ⟨n,keys,contract v,entry⟩
    simp [retain, h]
  · simp [retain, ok]

#print axioms exact
#print axioms sound
end Sigfactory.GeneratedDelegation
