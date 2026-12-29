namespace Chain.Recursive

variable {Call Value : Type}

-- A finite normal invocation either supplies a checked terminal value
-- or forwards an unchanged value from a strictly smaller subexecution.
-- No decrease in the Ruby arguments or total termination is assumed.
theorem normal (run : Call → Value → Prop) (size : Call → Nat)
    (terminal : Call → Value → Prop) (ok : Value → Prop)
    (covers : ∀ c v, run c v → terminal c v ∨
      ∃ child, size child < size c ∧ run child v)
    (check : ∀ c v, terminal c v → ok v) :
    ∀ c v, run c v → ok v := by
  intro c v h
  generalize bound : size c = n
  induction n using Nat.strongRecOn generalizing c with
  | ind n ih =>
    rcases covers c v h with done | ⟨child, smaller, next⟩
    · exact check c v done
    · exact ih (size child) (bound ▸ smaller) child next rfl

-- Without strict descent an unchecked false value can justify itself.
theorem circular :
    ∃ run : Unit → Bool → Prop,
      (∀ c v, run c v → v = true ∨ ∃ child, child = c ∧ run child v) ∧
      run () false := by
  exact ⟨fun _ _ => True, fun c _ h => .inr ⟨c, rfl, h⟩, trivial⟩

#print axioms normal
#print axioms circular
end Chain.Recursive
