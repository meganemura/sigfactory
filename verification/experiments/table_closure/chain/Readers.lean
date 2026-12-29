namespace Chain.Readers
variable {C W V : Type}

theorem pooled (possible : C → Prop) (writes : C → W → Prop)
    (store : W → V → Prop) (ok : V → Prop) :
    (∀ c, possible c → ∀ w, writes c w → ∀ v, store w v → ok v) ↔
    (∀ w, (∃ c, possible c ∧ writes c w) → ∀ v, store w v → ok v) := by
  constructor
  · rintro all w ⟨c, hc, hw⟩
    exact all c hc w hw
  · exact fun all c hc w hw => all w ⟨c, hc, hw⟩

theorem oneContextInsufficient :
    (∀ c : Bool, c = true → c = true) ∧ ¬ (∀ c : Bool, c = true) :=
  ⟨fun _ h => h, fun h => Bool.false_ne_true (h false)⟩

#print axioms pooled
#print axioms oneContextInsufficient
end Chain.Readers
