import FormatJson
namespace Sigfactory.FormatEncoder
open ControllerRenders FormatRender FormatSelection FormatJson

-- Observed effective encoder per route, including both cached instances.
inductive Route where
  | empty | noEscape | fresh
  deriving DecidableEq

structure Registry where
  empty : Bool
  noEscape : Bool
  fresh : Bool

-- true denotes the modeled standard implementation.
def standard (s : Registry) : Route → Bool
  | .empty => s.empty
  | .noEscape => s.noEscape
  | .fresh => s.fresh

-- ActiveSupport's writer publishes the class before constructing caches.
def publish (s : Registry) (builtin : Bool) (cache1 cache2 : Bool) : Registry :=
  if cache1 then ⟨builtin, if cache2 then builtin else s.noEscape, builtin⟩
  else { s with fresh := builtin }

theorem installed (s : Registry) (r : Route) :
    standard (publish s true true true) r = true := by cases r <;> rfl

example : let s := publish ⟨false,false,false⟩ true true false
          standard s .fresh = true ∧ standard s .noEscape = false := by decide

-- Native dump either raises or supplies text. Escape can fail or mutate
-- text, and the return of gsub! is discarded. Only the outer tag matters.
structure Trace where
  dump : Option Nat
  escape : Bool
  rewrite : Nat → Option Nat
  custom : Outcome

def encode (builtin : Bool) (t : Trace) : Outcome :=
  if builtin then
    match t.dump.bind (fun n => if t.escape then t.rewrite n else some n) with
    | none => .raises
    | some n => .returns (.string n)
  else t.custom

theorem hash_normal (arms : List Arm) (base : Nat → Handler)
    (s : Registry) (route : Nat → Route) (trace : Nat → Trace)
    (key id : Nat) (out value : Value)
    (picked : select arms key = some id)
    (trusted : standard s (route id) = true)
    (encoded : encode (standard s (route id)) (trace id) = .returns out)
    (returned : run (handler (.other 0) out (base id)) = .returns value) :
    isString value = true := by
  rw [trusted] at encoded
  simp only [encode, ite_true] at encoded
  split at encoded
  · contradiction
  · cases encoded
    exact json_normal arms (fun _ => .other 0) (fun _ => .string _) base key id
      (fun _ _ => Or.inr rfl) picked value returned

#print axioms hash_normal
end Sigfactory.FormatEncoder
