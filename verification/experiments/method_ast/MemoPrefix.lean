import MemoOptional

namespace MemoPrefix
open Truthiness MemoWrites MemoResult

-- An event ID denotes an observed effect. A missing result denotes an
-- exception (its identity, if observed, must be recorded in the trace).
structure Observation where
  events : List Nat
  field : Value
  result : Option Value
  deriving DecidableEq

def hit (v : Value) : Observation := ⟨[], v, some v⟩

-- Both programs start from the same heap. When invoked, the prefix
-- and the constructor have the same transitions in either program.
structure Run where
  old : Value
  events : List Nat
  afterPrefix : Value
  localValue : Option Value
  build : Value → Observation

def fallback (r : Run) : Observation :=
  match r.localValue with
  | none => ⟨r.events, r.afterPrefix, none⟩
  | some x =>
    let b := r.build x
    { b with events := r.events ++ b.events }

def eager (r : Run) : Observation :=
  if r.localValue.isSome && truth r.afterPrefix then
    { hit r.afterPrefix with events := r.events }
  else fallback r

def delayed (r : Run) : Observation :=
  if truth r.old then hit r.old else fallback r

theorem preserved (r : Run) :
    eager r = delayed r ↔
      (if truth r.old then
        if r.localValue.isSome && truth r.afterPrefix then
          r.events = [] ∧ r.afterPrefix = r.old
        else fallback r = hit r.old
      else
        (r.localValue.isSome && truth r.afterPrefix) = true →
          fallback r = { hit r.afterPrefix with events := r.events }) := by
  unfold eager delayed
  split <;> split <;> simp_all [hit] <;> exact eq_comm

-- The build contract covers successful assignment. The prefix can
-- change the field, so the write invariant must hold at the second read.
theorem normal (r : Run) (m output : Nat) (same : m = output)
    (sites : List Write) (ok : closed sites = true)
    (post : Reach m sites r.afterPrefix)
    (f : Value → Option Nat) (buildOk : ∀ x, (r.build x).result = (f x).map (Value.record m))
    (v : Value) (returned : (eager r).result = some v) :
    tag v = .named output := by
  cases e : r.localValue with
  | none => simp [eager, fallback, e] at returned
  | some x =>
    apply MemoOptional.normal m m output ⟨rfl, same.symm⟩ sites ok _ post (some x) f v
    cases t : truth r.afterPrefix <;>
      simpa [MemoOptional.evaluate, MemoOptional.bind, eager, e, t, hit, fallback, buildOk] using returned

#print axioms preserved
#print axioms normal
end MemoPrefix
