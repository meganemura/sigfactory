namespace ParentLookup

variable {α : Type}

inductive Decision where
  | take
  | stop
  | skip

variable (parent : α → Option α) (decideEdge : α → α → Decision)

-- Outer none denotes exhaustion. Inner none is a completed miss.
def walk : Nat → α → Option (Option α)
  | 0, _ => none
  | n + 1, x =>
    match parent x with
    | none => some none
    | some y =>
      match decideEdge x y with
      | .take => some (some y)
      | .stop => some none
      | .skip => walk n y

inductive Answer : α → Option α → Prop where
  | root {x} : parent x = none → Answer x none
  | hit {x y} : parent x = some y → decideEdge x y = .take → Answer x (some y)
  | barrier {x y} : parent x = some y → decideEdge x y = .stop → Answer x none
  | next {x y r} : parent x = some y → decideEdge x y = .skip → Answer y r → Answer x r

theorem finishes (depth : α → Nat)
    (down : ∀ x y, parent x = some y → depth y < depth x)
    (n : Nat) (x : α) (enough : depth x < n) :
    ∃ r, walk parent decideEdge n x = some r ∧ Answer parent decideEdge x r := by
  induction n generalizing x with
  | zero => omega
  | succ n ih =>
    cases h : parent x with
    | none => exact ⟨none, by simp [walk, h], .root h⟩
    | some y =>
      cases e : decideEdge x y with
      | take => exact ⟨some y, by simp [walk, h, e], .hit h e⟩
      | stop => exact ⟨none, by simp [walk, h, e], .barrier h e⟩
      | skip =>
        have := down x y h
        obtain ⟨r, hr, a⟩ := ih y (by omega)
        exact ⟨r, by simp [walk, h, e, hr], .next h e a⟩

theorem stays_inside (inside : α → Prop)
    (closed : ∀ x y, inside x → parent x = some y → inside y)
    {x r} (a : Answer parent decideEdge x r) (start : inside x) :
    ∀ z, r = some z → inside z := by
  induction a with
  | root | barrier => simp
  | hit h _ =>
    rintro z hz
    cases hz
    exact closed _ _ start h
  | next h _ _ ih => exact ih (closed _ _ start h)

end ParentLookup
