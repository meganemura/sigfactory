---
title: "RBS × Lean 2: What changes when we weaken a premise?"
---

::: summary In this chat
One branch of the badge code returns `nil`. Keep the conclusion and generalize the proof to cover more cases.
:::

## 1. Which premise got in the way?

**Mina**: My badge returns `"Paid"` after payment and `nil` otherwise. Its return type is `String?`, meaning a string or `nil`. Both results fit, right?

**Haru**: Right. But [our proof for two strings](reuse-a-theorem.md), `twoTexts`, asks for evidence that both branches are text. That’s a problem for the unpaid guest’s `nil`.

**Mina**: What if we only ask each branch to be either text or `nil`?

**Haru**: That’s a weaker premise. Every pair that met the old condition also meets the new one. Does the converse hold?

**Mina**: “Paid” and `nil` work only with the new condition!

## 2. Keep the conclusion exactly the same

**Haru**: Find `namespace Badge` in [the Lean file](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean). The expression `pick b x y` chooses `x` or `y` according to `b`. The predicate `Fits` means text or absent.

**Mina**: We used to need `hx : x = .text`. Now `hx : Fits x` will do.

```lean
theorem bothFit (b : Bool) (x y : Kind)
    (hx : Fits x) (hy : Fits y) :
    Fits (pick b x y) := by
  rcases eitherBranch b x y with left | right
  · rw [left]
    exact hx
  · rw [right]
    exact hy
```

**Haru**: Again we use `eitherBranch`. On the first path, the result equals `x`. What’s left after `rw [left]` replaces the result with `x` in the goal?

**Mina**: It’s `Fits x`. We already have that in `hx`, so `exact hx` supplies it. No need to find out whether it was a string or `nil`.

**Haru**: That’s generalization. The conclusion `Fits (pick b x y)` is unchanged and the theorem covers more inputs. Weaker premises give us a stronger theorem here.

## 3. Check both badges

**Mina**: Let’s try it on my badge.

```lean
theorem captionFits (b : Bool) :
    Fits (pick b .text .absent) := by
  exact bothFit b .text .absent
    (Or.inl rfl) (Or.inr rfl)
```

**Haru**: The proof `Or.inl rfl` gives the text alternative and `Or.inr rfl` gives the absent one. Either way, the result fits `String?` for every `b`.

**Mina**: Can we recover the old theorem about two strings from this one?

```lean
example (b : Bool) (x y : Kind)
    (hx : x = .text) (hy : y = .text) :
    Fits (pick b x y) :=
  bothFit b x y (Or.inl hx) (Or.inl hy)
```

**Haru**: Yes. The premises `hx` and `hy` tell us both are text, so we can take the left alternative for each one.

**Mina**: Could I use just the old theorem to get the new one?

**Haru**: Applying a theorem that needs two strings never accounts for `nil`. We went back to an earlier result, the fact that we get one of the two branches.

## 4. How far can we go?

**Haru**: Can we drop the right premise `hy` altogether? Suppose an unpaid guest gets the integer `0` instead of `nil`.

**Mina**: When `b` is `false` we get a number. It’s neither text nor `nil`.

**Haru**: That’s a counterexample. The symbol `¬` means “not”. If we assume `Fits` holds, neither of the two equalities is possible for a number.

```lean
example : ¬ Fits (pick false .text .number) := by
  intro h
  rcases h with h | h <;> cases h
```

**Mina**: What if I change the RBS to `String | Integer | nil`?

**Haru**: That allows more results and changes the promise to the caller. Our callers rely on `String?`. We wanted more implementations to share the proof while keeping that promise.

::: summary What Mina learned
- Check that the old premises imply the new ones, find a case only the new ones admit and compare the conclusions.
:::

**Haru**: [Let’s read a theorem from sigfactory](axioms-and-facts.md). How general is it?
