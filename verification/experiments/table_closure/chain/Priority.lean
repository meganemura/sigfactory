namespace Chain.Priority

variable {Source Value : Type}

-- Fix a single normalized key. Each source supplies a present value
-- (possibly Ruby nil), an absent key, or either on different runs.
structure Inputs (Source Value : Type) where
  present : Source → Value → Prop
  absent : Source → Prop

inductive Select (g : Inputs Source Value) : List Source → Value → Prop where
  | hit {s rest v} : g.present s v → Select g (s :: rest) v
  | pass {s rest v} : g.absent s → Select g rest v → Select g (s :: rest) v

def Check (g : Inputs Source Value) (ok : Value → Prop) : List Source → Prop
  | [] => True
  | s :: rest => (∀ v, g.present s v → ok v) ∧ (g.absent s → Check g ok rest)

theorem exactCheck (g : Inputs Source Value) (ok : Value → Prop) (sources : List Source) :
    Check g ok sources ↔ ∀ v, Select g sources v → ok v := by
  induction sources with
  | nil =>
    constructor
    · intro _ _ h
      cases h
    · intro _
      trivial
  | cons s rest ih =>
    constructor
    · intro h v route
      cases route with
      | hit x => exact h.1 v x
      | pass a sub => exact ih.mp (h.2 a) v sub
    · intro h
      exact ⟨fun v x => h v (.hit x), fun a => ih.mpr (fun v r => h v (.pass a r))⟩

inductive Origin where | cache | path | query | body
open Origin

-- A cached map is a whole alternative, not an overlay. An absent
-- key in that map cannot fall through to an uncached source.
def Request (g : Inputs Origin Value) (v : Value) :=
  Select g [cache] v ∨ Select g [path, query, body] v ∨ Select g [path, query] v

theorem requestCheck (g : Inputs Origin Value) (ok : Value → Prop) :
    (∀ v, Request g v → ok v) ↔
    Check g ok [cache] ∧ Check g ok [path, query, body] := by
  constructor
  · intro h
    exact ⟨(exactCheck ..).mpr (fun v r => h v (.inl r)),
      (exactCheck ..).mpr (fun v r => h v (.inr (.inl r)))⟩
  · rintro ⟨hc, hm⟩ v (r | r | r)
    · exact (exactCheck ..).mp hc v r
    · exact (exactCheck ..).mp hm v r
    · apply (exactCheck g ok [path, query]).mp _ v r
      exact ⟨hm.1, fun a => ⟨(hm.2 a).1, fun _ => trivial⟩⟩

#print axioms exactCheck
#print axioms requestCheck
end Chain.Priority
