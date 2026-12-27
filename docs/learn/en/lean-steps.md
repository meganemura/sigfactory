---
title: "Lean Basics 4: Rewrite using a hypothesis"
---

::: summary In this chat
Suppose two booths sell equal counts. Show that adding the same amount preserves equality.
:::

**Mina**: Both booths sold the same number of tickets. If each sells one more, they still match.

**Haru**: Call the natural numbers `a` and `b`. Give the hypothesis that they’re equal the name `h`.

```lean
theorem booths (a b : Nat) (h : a = b) :
    a + 1 = b + 1 := by
  rw [h]
```

**Mina**: I placed the cursor just after `by` and saw `⊢`.

**Haru**: To its right is the goal. Above it you have `h : a = b`. The tactic `rw` rewrites. What happens if you replace `a` with `b`?

**Mina**: `b + 1 = b + 1`. That closes it. Can I go the other way?

**Haru**: Try `rw [← h]`. Both sides become `a + 1`. Now how about proving that equality works in reverse?

```lean
example (a b : Nat) : a = b → b = a := by
  intro h
  exact h.symm
```

**Mina**: So the arrow reads “if this, then that.”

**Haru**: Yes. Use `intro h` to take the premise as a hypothesis. The proof `h.symm` reverses the equality. Use `exact` to supply a proof that fits the goal.

::: summary What Mina learned
- Hypotheses are facts you may use. The goal is what you need to show.
:::

**Haru**: Up next — [Split into two cases](lean-cases.md).
