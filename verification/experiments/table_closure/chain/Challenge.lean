namespace Chain.Challenge
variable {S : Type}

inductive Blocked (missing : S → Prop) (needs : S → S → Prop) : S → Prop where
  | direct {x} : missing x → Blocked missing needs x
  | next {x y} : needs x y → Blocked missing needs y → Blocked missing needs x

theorem exclude {missing : S → Prop} {needs : S → S → Prop}
    (accepted : S → Prop) (covered : ∀ x, accepted x → ¬ missing x)
    (closed : ∀ x y, accepted x → needs x y → accepted y)
    {x} (blocked : Blocked missing needs x) : ¬ accepted x := by
  induction blocked with
  | direct h => exact fun ok => covered _ ok h
  | next edge _ ih => exact fun ok => ih (closed _ _ ok edge)

#print axioms exclude
end Chain.Challenge
