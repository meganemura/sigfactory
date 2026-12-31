import CoreRuby

namespace LiteralDispatch
open Sigfactory.CoreRuby

/-- Every reachable definition must be a covered literal. -/
def covered (p : Program) (reach : Reach) (c : ClassId) (m : MethodName)
    (ts : List Ty) : Bool :=
  (p.reachableDefs reach c m).all fun entry =>
    match entry.2 with
    | .lit t => decide (t ∈ ts)
    | _ => false

/-- The actual dispatch must be within reach and the table exact at entry.
    No invariant about other method evaluations is required. -/
theorem sound {lib p reach c m ts owner body oid s₁ s₂ out}
    (check : covered p reach c m ts = true)
    (exactTable : State.methodsExactOn p reach c s₁)
    (within : reach c owner = true)
    (lookup : s₁.methods owner m = some body)
    (run : Eval lib p oid body s₁ s₂ out) :
    out ≠ .exhausted ∧ ∀ v, out = .val v → v.inUnion ts := by
  obtain ⟨cls, hc, hn, md, hm, hname, hb⟩ := exactTable owner m body within lookup
  have member : (owner, body) ∈ p.reachableDefs reach c m := by
    apply List.mem_flatMap.mpr
    refine ⟨cls, List.mem_filter.mpr ⟨hc, by rw [hn]; exact within⟩, ?_⟩
    exact List.mem_map.mpr ⟨md, List.mem_filter.mpr ⟨hm, by simp [hname]⟩, by simp [hn, hb]⟩
  have ok := List.all_eq_true.mp check _ member
  cases body <;> try contradiction
  case lit t =>
    have ht : t ∈ ts := of_decide_eq_true ok
    cases run with
    | lit hv =>
      refine ⟨by simp, ?_⟩
      intro v he
      cases he
      exact ⟨t, ht, hv⟩

#print axioms sound
end LiteralDispatch
