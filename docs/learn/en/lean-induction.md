---
title: "Lean Basics 6: Does it work for any number?"
---

::: summary In this chat
Count tickets one at a time. Use induction to prove that the total is right for any count.
:::

**Mina**: We give two stamps per ticket. If I count one ticket at a time, will I always get twice the ticket count?

**Haru**: Let’s define how to count. A natural number, `Nat`, starts at zero. For `n + 1` tickets, count the first `n`, then add two.

```lean
def stamps : Nat → Nat
  | 0 => 0
  | n + 1 => stamps n + 2

#eval stamps 3
```

**Mina**: I get 6. It calls itself. When does it stop?

**Haru**: That’s recursion. Each call uses one fewer ticket and stops at zero. Can we prove `stamps n = 2 * n` for every count?

**Mina**: Zero tickets give zero stamps. If the counts match so far, both sides go up by two for the next ticket.

**Haru**: That’s induction. Put the starting point under `zero` and the step to the next number under `succ`.

```lean
theorem stamps_total (n : Nat) :
    stamps n = 2 * n := by
  induction n with
  | zero => rfl
  | succ k ih =>
    change stamps k + 2 = 2 * k + 2
    rw [ih]
```

**Mina**: Doesn’t `ih` assume the very thing we want to prove?

**Haru**: Only for the previous count, `stamps k = 2 * k`. That’s the induction hypothesis. The goal is about the next count, `k + 1`.

**Haru**: The `change` line unfolds both sides by definition. Then `rw [ih]` replaces `stamps k` on the left. Now the two sides match.

**Mina**: Why does `2 * (k + 1)` become `2 * k + 2`?

**Haru**: Natural number multiplication is defined so that increasing the right argument by one adds another copy of the left argument. That’s why computation alone can expose that shape.

**Mina**: I want to try this. What if each ticket gets three stamps?

**Haru**: First change only the 2 in the function to 3 and see where the proof stops. Then replace every 2 in the statement and the `change` line with 3 too. It works again.

**Mina**: We proved the counting rule. Someone could still forget to stamp a ticket.

**Haru**: Exactly. For more practice writing your own functions, try the exercises in [Functional Programming in Lean](https://lean-lang.org/functional_programming_in_lean/).

::: summary What Mina learned
- Prove the starting point and show how to take one more step.
:::
