---
title: "RBS × Lean 1: Use a theorem in another proof"
---

::: summary In this chat
A badge should show text only after payment. Describe the return type in RBS and follow the branches in Lean.
:::

## 1. What goes beside the name?

**Mina**: I’m Mina. At the festival desk, I want to put “Paid” on a badge only if the guest has paid. Otherwise I’ll leave it blank.

```ruby
class Badge
  def caption(paid)
    paid ? "Paid" : nil
  end
end
```

**Haru**: I’m Haru. When `paid` is `true` we get the string `"Paid"`. When it’s `false` we get `nil`, meaning no value. Can you write the return type in RBS?

**Mina**: The input is a `bool`, either `true` or `false`. The result can be a string or `nil`. How about this?

```rbs
class Badge
  def caption: (bool paid) -> String?
end
```

**Haru**: Yes. The last `?` allows `nil`. In the Ruby code, the question mark does a different job. It selects between two alternatives.

**Mina**: If I swap the two results and give “Paid” to the wrong people, would it still fit the signature?

**Haru**: Exactly. Matching the type and following the payment rule are two different questions. Let’s explain why the result fits its type whichever way we go.

## 2. Model a single choice

**Haru**: Let’s build a small model in Lean. Forget the letters in the string and keep just three kinds of result. Text, no value, or a number. We’ll use the number to test a mistake later.

**Haru**: [Open the proofs in your browser](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean) and search for `namespace Badge`. The code for this series is there in order.

```lean
inductive Kind where
  | text | absent | number

def pick (paid : Bool) (yes no : Kind) : Kind :=
  if paid then yes else no

def Fits (k : Kind) : Prop :=
  k = .text ∨ k = .absent
```

**Mina**: The function `pick` takes the `yes` branch if the guest paid and the `no` branch otherwise. Which one does `Fits` pick?

**Haru**: `Fits` is a proposition, a statement we can prove. `Prop` is the type of propositions. The symbol `∨` reads “or”, so `Fits` says the result is text or absent, just as `String?` requires.

## 3. Name the first theorem

**Mina**: Even if I know nothing about payment, the result of `pick` has to be one of its two inputs.

**Haru**: Let’s make that a theorem. The flag `b` decides which way to go. The kinds on the two sides are `x` and `y`. The tactic `cases b` considers `false` first, then `true`.

```lean
theorem eitherBranch (b : Bool) (x y : Kind) :
    pick b x y = x ∨ pick b x y = y := by
  cases b
  · exact Or.inr rfl
  · exact Or.inl rfl
```

**Mina**: The first case gives `y`. Is that why we take the right side?

**Haru**: Yes. `Or.inr` proves the right alternative and `Or.inl` the left. After computation we have `y = y` or `x = x`. The proof `rfl` settles either one.

## 4. Use the result without inspecting payment again

**Haru**: Try a simpler badge first. Show “Paid” or “Pending”. If both sides are text, can we prove the result fits `String?`?

**Mina**: The first theorem says we get `x` or `y`. We know each is text, so yes.

```lean
theorem twoTexts (b : Bool) (x y : Kind)
    (hx : x = .text) (hy : y = .text) :
    Fits (pick b x y) := by
  rcases eitherBranch b x y with left | right
  · exact Or.inl (left.trans hx)
  · exact Or.inl (right.trans hy)
```

**Haru**: The premises `hx` and `hy` say that `x` and `y` are text. The tactic `rcases` takes the result of `eitherBranch` and splits the proof into two paths.

**Mina**: So `left.trans hx` joins “the result equals `x`” and “`x` is text”. Why do both paths finish with `Or.inl`?

**Haru**: Now the “or” is inside `Fits`. Is the result text or absent? Both paths give text, so both use the left alternative.

**Mina**: But my badge has `nil` on one side. I can’t use that theorem yet.

::: summary What Mina learned
- The first theorem tells us how the choice behaves. The second combines that result with facts about each branch.
:::

**Haru**: [Let’s weaken the premises](weaker-premises.md). Can we keep the conclusion and cover your badge too?
