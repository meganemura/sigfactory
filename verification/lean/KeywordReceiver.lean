import KeywordSites

namespace Sigfactory.KeywordReceiver
open KeywordRead KeywordEffects KeywordSites

inductive Boundary where
  | bindingFailure
  | missing
  | skip
  | proceed (receiver : Nat)
  deriving DecidableEq

-- Stop before evaluating arguments, even if the eventual send would fail.
def next (safe : Bool) : Result → Boundary
  | .unbound => .bindingFailure
  | .keyError => .missing
  | .value n => if safe && n == 0 then .skip else .proceed n

def recover : Boundary → Result
  | .bindingFailure => .unbound
  | .missing => .keyError
  | .skip => .value 0
  | .proceed n => .value n

theorem roundTrip (safe r) : recover (next safe r) = r := by
  cases r with
  | value n => cases safe <;> cases n <;> rfl
  | _ => rfl

theorem same (safe a b) : next safe a = next safe b ↔ a = b := by
  constructor
  · intro h
    simpa only [roundTrip] using congrArg recover h
  · exact congrArg (next safe)

theorem atReceivers (obj key start steps) :
    check obj key start steps = true ↔
      ∀ xs, Site steps xs →
        ∀ entries : Defaults.Named, Possible obj key start xs (entries.lookup key).isSome →
          ∀ safe : Bool, next safe (read false (some entries) key) =
            next safe (read true (some entries) key) := by
  simp only [same, forall_const, atSites]

-- An unchanged continuation may observe less than this boundary.
theorem compose {safe a b} (h : next safe a = next safe b)
    {α : Type} (observe : Boundary → α) :
    observe (next safe a) = observe (next safe b) := congrArg observe h

#print axioms atReceivers
end Sigfactory.KeywordReceiver
