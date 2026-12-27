---
title: "Lean · Chat 12: What is proved, and what is not"
---

::: summary In this chat
sigfactory introduces itself with the words "Verified RBS Generation". This chat separates what is proved from what is not.
:::

## 1. Proved, and still below zero

**Sora**: A coupon for 300 yen, on something that costs 100 yen. Ruby and Lean gave different answers.

**Haru**: Yes. Take the example from [chat 10 (tests and proofs)](test-and-proof.md). Let's prove in Lean that the price never goes below 0.

::: pin
```lean
def discounted (price off : Nat) : Nat :=
  price - off

theorem never_negative (price off : Nat) :
    0 ≤ discounted price off := by
  unfold discounted
  omega
```
:::

**Sora**: Lean says nothing. We passed.

**Haru**: And when you run it in Ruby?

```ruby
discounted(100, 300)  # => -200
```

**Sora**: Below zero. But we proved it! Was the proof wrong?

**Haru**: The proof is right. `Nat` in Lean has no numbers below 0, so a subtraction stops at 0.
`Integer` in Ruby does not stop.

**Sora**: So we proved something about the `discounted` in Lean, and not about the `discounted` in Ruby.

**Haru**: +👍

::: unpin
:::

## 2. The model and the real thing

**Haru**: What we wrote in Lean is a **model** of the real thing. It copies only the rule.
It is not a Rails model. It is more like a model of a ship.

**Haru**: Our model was a bad copy. Let's change `Nat` to `Int`, whole numbers that can go below 0. Then Lean refuses the proof. It even describes the case that breaks it.

```
error: omega could not prove the goal:
a possible counterexample may satisfy
the constraints
  a - b ≤ -1
where
 a := price
 b := off
```

**Sora**: "The price minus the discount is -1 or less." That is my 100 yen and 300 yen.

**Sora**: So how do you check that a model matches the real thing?

**Haru**: We run the real thing, and compare its answers with the model. That is a test, not a proof.

## 3. One real contract

**Haru**: Let's look at a real contract of sigfactory. It is about `present?` on the record of a model.

::: pin
```ruby
# The code inside Rails
def present?
  true
end
```
```lean
def present (_record : Rec) : Bool := true

theorem present_is_true (record : Rec) :
    present record = true := rfl
```
:::

**Sora**: The first is the real thing, and the second is the model.

**Haru**: Yes. `Rec` stands for any kind of record.

**Sora**: The theorem says "for any record, `present` is `true`". I can read it!

**Haru**: :wow:

**Haru**: `rfl` is a proof that says "look, they are the same". This contract is very short, so the proof is short too.

| Part of the contract | Here |
| --- | --- |
| Premise | The code of `present?` in Rails is the code above |
| Model and theorem | It is `true` for any record |
| Compare with the real thing | Run the real Rails, and it gives `true` |
| Type | `def present?: () -> true` |

**Haru**: `-> true` is the type of a method that always returns `true`. It says more than `bool`.

**Sora**: In [chat 7 (Rails methods)](rails-methods.md), a contract had only two parts, premises and types.

**Haru**: Your app uses only those two. The two in the middle are the evidence that we collect before the contract goes into sigfactory.

::: unpin
:::

## 4. Where the proof ends

**Haru**: Now let's sort all the work that sigfactory does.

::: pin
| What we want to know | Proof | How we check it |
| --- | --- | --- |
| Are the facts of the app right? | No | Tests |
| Is the type of a contract right for its model? | For many | A theorem for the contract. For some, we only hold what we saw against the model |
| Does the model match the real Rails? | No | Run the real one and compare |
| When types are taken back, is nothing left over and nothing lost? | Yes | The two theorems of [chat 11 (reading Lean theorems)](reading-lean.md) |
| Did the chosen types reach the RBS unchanged? | Yes | Read the RBS again and look for differences. A theorem says that this check misses none |
| Are the types of your own code right? | Part | Only begun. Mostly tests |
| The RBS parser and the type checker | No | We trust them |
:::

**Sora**: "Yes" and "for many" make three. All three are about the types of contracts.

**Haru**: Right. And the proofs are about the rules. Tests check that the Ruby program follows those rules.

**Sora**: So does Lean check the RBS of my app?

**Haru**: No. Lean does not look at the RBS of your app.
It runs only where sigfactory is built. So you do not have to install Lean either.

**Sora**: So "Verified" does not mean "all of it is right".

**Haru**: Today it means this: for the types of contracts, there are proofs about how they are chosen, how they are taken back, and how we check what reached the RBS. These proofs do not cover every path that generates a type.
[This document](https://github.com/meganemura/sigfactory/blob/main/docs/verified-rbs-generation.md) describes the border in detail. To look inside the proofs, there are the [sigfactory case studies](prove-a-contract.md).

::: unpin
:::

::: summary What Sora learned
- A proof speaks about the model in Lean. To see if the model matches the real thing, you run the real thing.
- The rules that choose the types of contracts and take them back have proofs, and so do the types of many contracts.
- Reading the app, and the types of your own code, are still mostly tested.
:::

**Sora**: So how much of sigfactory works today?

**Haru**: Let's look at the numbers in [the next chat](how-far.md).
