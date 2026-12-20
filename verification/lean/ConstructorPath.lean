import ConstructorInventory

namespace Sigfactory.ConstructorPath
open ConstructorInventory

-- Events in the restricted source language. An escape may change both
-- the argument shape and values, even if the written call could not bind.
inductive Event where
  | instanceDef | directNew | escape
  deriving DecidableEq

structure Frame (V : Type) where
  shape : ArgumentBinding.Shape
  username : V
  docPath : V

variable {V : Type}

def transfer (rewrite : Frame V → Frame V) (f : Frame V) : Event → Frame V
  | .escape => rewrite f
  | _ => f

theorem preserved (events : List Event) (safe : Event.escape ∉ events)
    (rewrite : Frame V → Frame V) (f : Frame V) :
    events.foldl (transfer rewrite) f = f := by
  induction events generalizing f with
  | nil => rfl
  | cons e es ih =>
    simp only [List.mem_cons, not_or] at safe
    rw [List.foldl_cons, ih safe.2]
    cases e with
    | escape => exact False.elim (safe.1 rfl)
    | _ => rfl

-- The entry rule now follows from the call step, instead of being supplied
-- separately for each caller. This covers only paths represented by events.
theorem selectedInputs (sites : List Located) (names : List String) (target : Located)
    (a : sites.filter (compatible names) = [target])
    (b : sites.filter localFit = [target])
    (events : List Event) (safe : Event.escape ∉ events)
    (rewrite : Frame V → Frame V) (p : V → Prop)
    (values : Located → V × V)
    (source : p (values target).1 ∧ p (values target).2)
    (c : Located) (hc : c ∈ sites)
    (f : Frame V)
    (path : events.foldl (transfer rewrite)
      ⟨encode names c, (values c).1, (values c).2⟩ = f)
    {S : Type} (body : S → S) (before after : S)
    (ran : ArgumentBinding.callStep params f.shape body before = .ran after) :
    c = target ∧ p f.username ∧ p f.docPath := by
  rw [preserved events safe] at path
  subst f
  apply inputs sites names target a b p
    (fun site u d => ArgumentBinding.Binds params (encode names site) ∧
      u = (values site).1 ∧ d = (values site).2) _ _ c hc
  · refine ⟨?_, rfl, rfl⟩
    by_cases h : ArgumentBinding.Binds params (encode names c)
    · exact h
    · change ArgumentBinding.callStep params (encode names c) body before = _ at ran
      rw [ArgumentBinding.unbound_call_runs_nothing _ _ _ _ h] at ran
      contradiction
  · exact fun _ _ _ h => Or.inl h.1
  · rintro u d ⟨_, rfl, rfl⟩
    exact source

end Sigfactory.ConstructorPath
