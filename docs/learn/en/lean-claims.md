---
title: "Lean Basics 3: From calculation to proof"
---

::: summary In this chat
Give Lean an equality. Compare a single example with a claim about every natural number.
:::

**Mina**: `#eval 2 + 0` gave me 2. Have I proved that adding zero always keeps the number?

**Haru**: You checked just 2. Start with the proposition “two plus zero equals two.” A proposition is a statement we can ask to prove.

```lean
example : 2 + 0 = 2 := by
  rfl
```

**Mina**: So `=` and `:=` have different jobs.

**Haru**: The `=` claims equality. After `:=` comes the proof. Use `by` to start a sequence of proof steps called tactics.

**Mina**: What does `rfl` do?

**Haru**: It works when the two sides agree by definition, including computation. Change the 2 on the right to 3. The proof fails.

**Mina**: How do I say it for any natural number?

```lean
theorem addNothing (n : Nat) :
    n + 0 = n := by
  rfl
```

**Haru**: The keyword `theorem` names a theorem. Here `n` is any natural number. Addition on natural numbers is defined to return the left side when the right side is zero.

**Mina**: Will the same step prove `0 + n = n`?

**Haru**: We don’t know what’s on the right of the plus sign, so `rfl` alone won’t do. Here’s a theorem Lean already knows.

```lean
example (n : Nat) : 0 + n = n := by
  exact Nat.zero_add n
```

**Mina**: How do I read `Nat.zero_add n`?

**Haru**: It applies the theorem “zero plus a number equals that number” to our `n`. The tactic `exact` supplies that proof directly.

::: summary What Mina learned
- The claim before the proof determines what the proof covers.
:::

**Haru**: Up next — [Rewrite using a hypothesis](lean-steps.md).
