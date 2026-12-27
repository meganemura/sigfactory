---
title: "Lean Basics 1: Your first line of Lean"
---

::: summary In this chat
Try a calculation in the browser. No programming or proof experience needed.
:::

**Mina**: I’m Mina. I’m keeping the accounts for a festival. Can Lean tell me whether my calculations are right?

**Haru**: I’m Haru. Lean can calculate. You can also write a proof that a rule always holds, and Lean checks the proof. Let’s start with a calculation.

**Haru**: [Open Lean in your browser](https://live.lean-lang.org/), clear the editor and paste these two lines. Put the cursor on each line to see its result in the information panel.

```lean
#eval 2 * 300
#check (600 : Nat)
```

**Mina**: I see `600` and `600 : Nat`. The first is two tickets at 300 yen. What’s the second?

**Haru**: `#check` asks for the type, the kind of value. To the right of the colon, `Nat` means natural numbers, starting at 0, 1, 2 and up.

**Mina**: What if I subtract three tickets when I have only two?

```lean
#eval (2 : Nat) - 3
#eval (2 : Int) - 3
```

**Haru**: Guess before you run it. The integer type `Int` includes negative numbers too.

**Mina**: I got 0 and −1! Natural number subtraction stops at zero. I’ll use integers if I need to see a deficit.

**Haru**: Right. For each page, clear the editor and paste the code in order. If an experiment leaves a red mark, undo that edit before moving on.

::: summary What Mina learned
- Use `#eval` for a value and `#check` for its type.
:::

**Haru**: Up next — [Give a calculation a name](lean-functions.md).
