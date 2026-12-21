import MemoConstructor

namespace MemoWrites
open MemoConstructor MemoResult Truthiness

inductive Write where
  | cached | reset | foreign
  deriving DecidableEq

def closed (sites : List Write) := sites.contains .cached && !sites.contains .foreign

inductive Reach (m : Nat) (sites : List Write) : Value → Prop where
  | initial : Reach m sites .nil
  | cached {v} (prior : Reach m sites v) (enabled : .cached ∈ sites) (id : Nat) :
      Reach m sites (memo m id v)
  | reset (enabled : .reset ∈ sites) : Reach m sites .nil
  | foreign (enabled : .foreign ∈ sites) (v : Value) : Reach m sites v

theorem safe {m sites v} (ok : closed sites = true) (seen : Reach m sites v) (id : Nat) :
    tag (memo m id v) = .named m := by
  induction seen generalizing id with
  | initial | reset => exact result _ _ _ (.inl rfl)
  | cached _ _ n ih => exact result _ _ _ (.inr (List.mem_singleton.mpr (ih n)))
  | foreign h _ => simp [closed, h] at ok

theorem exact (m : Nat) (sites : List Write) (existsSite : .cached ∈ sites) :
    closed sites = true ↔ ∀ v, Reach m sites v → ∀ id, tag (memo m id v) = .named m := by
  constructor
  · intro ok v seen id
    exact safe ok seen id
  · intro all
    by_cases h : Write.foreign ∈ sites
    · have bad := all (.text "") (.foreign h _) 0
      simp [memo, orElse, truth, tag] at bad
    · simp [closed, existsSite, h]

#print axioms exact
end MemoWrites
