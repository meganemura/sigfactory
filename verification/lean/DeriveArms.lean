import DeriveRbs

namespace Sigfactory.CoreRuby.Chain

/-- Keys must have a common interpretation. The RBS adapter supplies
absolute leaf names and expands optionals to a union with nil. -/
def sameArms (left right : List String) : Bool :=
  left.all (fun x => right.contains x) && right.all (fun x => left.contains x)

inductive Arms (meaning : String → Rbs) : Rbs → List String → Prop where
  | atom (key) : Arms meaning (meaning key) [key]
  | union {a b xs ys} : Arms meaning a xs → Arms meaning b ys →
      Arms meaning (.union a b) (xs ++ ys)

theorem Arms.spec {meaning r xs} (h : Arms meaning r xs) (anc v) :
    r.holds anc v ↔ ∃ x ∈ xs, (meaning x).holds anc v := by
  induction h with
  | atom => simp
  | union _ _ left right =>
    simp only [Rbs.holds, left, right, List.mem_append]
    constructor
    · rintro (⟨x, hx, hv⟩ | ⟨y, hy, hv⟩)
      · exact ⟨x, .inl hx, hv⟩
      · exact ⟨y, .inr hy, hv⟩
    · rintro ⟨x, hx | hx, hv⟩
      · exact .inl ⟨x, hx, hv⟩
      · exact .inr ⟨x, hx, hv⟩

theorem sameArms_sound {meaning a b xs ys} (left : Arms meaning a xs)
    (right : Arms meaning b ys) (same : sameArms xs ys = true) (anc v) :
    a.holds anc v ↔ b.holds anc v := by
  simp [sameArms] at same
  rw [left.spec, right.spec]
  constructor
  · rintro ⟨x, hx, hv⟩
    exact ⟨x, same.1 x hx, hv⟩
  · rintro ⟨x, hx, hv⟩
    exact ⟨x, same.2 x hx, hv⟩

#print axioms sameArms_sound
end Sigfactory.CoreRuby.Chain
