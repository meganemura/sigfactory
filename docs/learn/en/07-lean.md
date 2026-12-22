---
title: "How it works · Chat 7: What is proved, and what is not"
---

::: summary In this chat
sigfactory calls its work "Verified RBS Generation". This chat separates what is proved in Lean from what is not.
:::

## 1. A test and a proof

**Sora**: A proof, as in math?

**Haru**: Yes. It is easier to see next to a test.

**Haru**: Say we want to check this: "0 plus any number is that number."

```ruby
0 + 1 == 1       # OK
0 + 99 == 99     # OK
```

**Sora**: Two tries, and both are right.

**Haru**: And 100? And 100 million?

**Sora**: I did not try those.

**Haru**: A test tells you only about what you tried. A proof tells you about every number.

```lean
theorem zero_plus (n : Nat) : 0 + n = n := by
  simp
```

**Haru**: This proof is written for a tool called **Lean**.
If the proof is wrong, Lean does not accept it.

**Sora**: So nobody has to say "it is probably right". A machine checks it.

**Haru**: +👍

## 2. What does sigfactory prove?

**Haru**: Here is one example. It is about **taking a type back**.

**Haru**: In chat 5, a type went back to `untyped` when its premise broke.
What about another type that relied on it?

**Sora**: That one has to go back too.

**Haru**: Say `press` relies on `crease`, and `crease` relies on `fold`.

```mermaid
flowchart TB
  P["press"] -->|"relies on"| C["crease"]
  C -->|"relies on"| F["fold"]
  X["pack"] -->|"relies on"| Y["seal"]
```

**Sora**: If `fold` breaks, `crease` breaks, and then `press` breaks.
`pack` and `seal` have nothing to do with it, so they can stay.

**Haru**: Perfect. That "perfect" has two parts, and both are proved.

::: pin
1. **It does not keep too much.** Everything a remaining type relies on also remains.
2. **It does not remove too much.** No type that could stay was removed.
:::

**Sora**: Without the second part, you could remove everything and call it safe.

**Haru**: Yes. And it holds for any number of types, however they rely on each other.

::: unpin
:::

**Haru**: The models of the contracts have proofs too. So does the method that checks that each chosen type arrived in the RBS unchanged.

## 3. What is not proved

**Sora**: So all of sigfactory is proved to be right!

**Haru**: :question:

**Haru**: I want to be clear about this. Not all of it.

| Part | How we check it |
| --- | --- |
| Choose and take back the types of contracts | Proof, and a comparison with the real Ruby code |
| Those types are in the RBS | A check that is proved |
| The model of a contract matches the real Rails | Run the real one and compare |
| Read the facts from the running app | Tests |
| Types for your own code (chat 6) | Tests and probes |
| The RBS parser, and Steep | We trust them |

**Sora**: There is no proof that the model matches the real thing?

**Haru**: A proof is about the model. If the model differs from the real thing, the proof can be right and still not help.

**Haru**: So we run the real Rails, and see that it gives the same answers as the model.

::: big
Where the proof ends,
and trust begins
:::

**Sora**: I feel safer when you tell me that.

**Haru**: [This document](https://github.com/meganemura/sigfactory/blob/main/docs/verified-rbs-generation.md) describes the border. The research now is about moving it.

**Sora**: Do I have to install Lean?

**Haru**: No. Lean runs only where sigfactory is built.

::: summary What Sora learned
- A test covers what you tried. A proof covers every case it speaks of.
- The rule that keeps or removes the types of contracts is proved: not too much, not too little.
- Reading the running app, and types for your own code, are tested and not proved.
:::

**Sora**: So how much of this works today?

**Haru**: [The last chat](08-how-far.md) has the numbers.
