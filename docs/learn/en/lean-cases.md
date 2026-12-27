---
title: "Lean Basics 5: Split into two cases"
---

::: summary In this chat
Does pressing a switch twice undo the change? Prove it by covering every case.
:::

**Mina**: We have a light switch at the festival. How do we prove two presses restore the original state?

**Haru**: Use `Bool` for the light. Its two values are `true` and `false`. Each line starting with a bar says what to do with one input.

```lean
def flipLight : Bool → Bool
  | true => false
  | false => true

#eval flipLight (flipLight true)
```

**Mina**: The result is `true`. I want to know about starting from `false` too.

**Haru**: Call the input `b`. The tactic `cases b` makes one goal for every possible value.

```lean
theorem twice (b : Bool) :
    flipLight (flipLight b) = b := by
  cases b
  · rfl
  · rfl
```

**Mina**: I see two dots. What’s left if I delete the last line?

**Haru**: A dot focuses on one goal. Delete the last line and the `true` case remains. With concrete values, `rfl` can check both by computation.

**Mina**: Would it still work if the first branch said `| true => true`?

**Haru**: Start from `false` and trace it. Two presses leave the light on. That’s a counterexample.

::: summary What Mina learned
- Splitting into cases gives a goal for every possibility.
:::

**Haru**: Up next — [Does it work for any number?](lean-induction.md)
