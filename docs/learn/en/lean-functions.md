---
title: "Lean Basics 2: Give a calculation a name"
---

::: summary In this chat
Write a function that prices tickets. Read its input and output types.
:::

**Mina**: Instead of multiplying by 300 each time, can I just ask for the price of some tickets?

**Haru**: Let’s name that calculation `ticketCost`. Something that takes input and gives a result is a function.

```lean
def ticketCost (count : Nat) : Nat :=
  count * 300

#check ticketCost
#eval ticketCost 2
```

**Mina**: Two copies of `Nat`. Are both natural numbers starting at zero?

**Haru**: Yes. First comes the type of the count, then the type of the price. The calculation follows `:=`. The type from `#check` reads `ticketCost (count : Nat) : Nat`. Without the parameter name, the type is `Nat → Nat`, a natural number in and a natural number out.

**Mina**: `ticketCost 2` gave me 600. For three tickets and a fee of 50, is it `ticketCost 3 + 50`?

**Haru**: Yes. Do `ticketCost (3 + 1)` and `ticketCost 3 + 1` give the same amount?

```lean
#eval ticketCost (3 + 1)
#eval ticketCost 3 + 1
```

**Mina**: 1200 and 901. With parentheses I added a ticket. Without them I added one yen!

::: summary What Mina learned
- A function takes an input and returns a value. A space passes an argument.
:::

**Haru**: Up next — [From calculation to proof](lean-claims.md).
