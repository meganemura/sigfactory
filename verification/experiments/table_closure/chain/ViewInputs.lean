namespace Chain.ViewInputs
variable {Key Value : Type}
abbrev Frame (K V : Type) := K → Option V

def Allowed (ok : Value → Prop) (v : Option Value) :=
  ∀ x, v = some x → ok x

theorem snapshot (ok : Value → Prop) (controller view read : Frame Key Value) (key : Key)
    (bound : Allowed ok (controller key))
    (assign : view key = controller key ∨ view key = none)
    (stable : read key = view key) : Allowed ok (read key) := by
  rw [stable]
  cases assign with
  | inl copy => rw [copy]; exact bound
  | inr missing => rw [missing]; intro x h; contradiction

theorem nameOnly :
    ∃ a b : Frame Unit Bool, Allowed (· = true) (a ()) ∧ ¬ Allowed (· = true) (b ()) := by
  exact ⟨fun _ => some true, fun _ => some false, fun _ h => (Option.some.inj h).symm,
    fun h => Bool.false_ne_true (h false rfl)⟩

#print axioms snapshot
#print axioms nameOnly
end Chain.ViewInputs
