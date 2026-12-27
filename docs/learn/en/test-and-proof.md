---
title: "Lean · Chat 10: A test and a proof"
---

::: summary In this chat
Sora's coupon code passes all of its tests. Then we try to prove that it is right, and find something that Sora only believed. This chat is for people who have never seen Lean.
:::

## 1. The tests pass

**Sora**: I wrote the discount of a coupon. With a coupon, the price is always lower.

```ruby
def discounted(price, off)
  price - off
end

discounted(500, 100) < 500    # => true
discounted(3000, 300) < 3000  # => true
```

**Haru**: How do you know that it is always lower?

**Sora**: I wrote two tests, and both pass.

**Haru**: How many pairs of a price and a discount are there?

**Sora**: More than I can count.

**Haru**: A test tells you only about the pairs that you tried.
To say "always", you need another way.

**Sora**: I cannot try all of them.

**Haru**: So instead you write down the reasons why it is true for any number. That is a **proof**.

## 2. A tool called Lean

**Sora**: A proof, as in math class? There, the teacher told me if it was right.

**Haru**: There is a tool that does the teacher's job. It is called **Lean**.

**Haru**: Lean is a programming language too. This is your method in Lean.

```lean
def discounted (price off : Nat) : Nat :=
  price - off

#eval discounted 500 100
```

**Haru**: `#eval` means "work it out and show me". Lean answers `400`.

**Sora**: What is `Nat`?

**Haru**: The type of the whole numbers from 0 up: 0, 1, 2, and so on. It is short for "natural number".

**Sora**: A type! It looks like RBS.

**Haru**: Let's put them next to each other.

| | Takes | Returns |
| --- | --- | --- |
| RBS | `(Integer price, Integer off)` | `-> Integer` |
| Lean | `(price off : Nat)` | `: Nat` |

**Haru**: Lean checks types as well. If you pass the string `"500"`, it refuses.

```
Application type mismatch: The argument
  "500"
has type
  String
but is expected to have type
  Nat
```

**Sora**: "`"500"` is a `String`, but a `Nat` is expected." Steep told me the same in [chat 2 (type basics)](what-is-a-type.md)!

## 3. Write a claim

**Haru**: Let's write your first test in Lean.

```lean
theorem one_case :
    discounted 500 100 < 500 := by
  decide
```

**Haru**: `theorem` starts a claim with its proof, and `one_case` is its name.
The claim is between `:` and `:=`. The proof comes after `by`.
`decide` means "work it out and check".

**Sora**: "Take 100 off 500, and you get less than 500." It is the same as my test.

**Haru**: Now I put names in the place of `500` and `100`.

::: pin
```lean
theorem always_lower (price off : Nat) :
    discounted price off < price := by
  unfold discounted
  omega
```
| You see | You read |
| --- | --- |
| `(price off : Nat)` | For any `price` and any `off` |
| `discounted price off < price` | The new price is lower than the old one |
:::

**Sora**: The numbers are gone.

**Haru**: That is the point. We did not choose a number, so the claim is about all of them.

**Haru**: Lean cannot simply work it out now, so the proof is different. It has two steps.

**Haru**: `unfold` means "replace `discounted` with the subtraction inside it".
`omega` means "only subtraction and comparison are left, so let the machine do the rest".

**Haru**: What does Lean say? This is the first line of a long message.

```
error: omega could not prove the goal
```

**Sora**: It could not prove it. Why?

**Haru**: There are two possible reasons. The proof is not good enough, or the claim is wrong.

**Sora**: A coupon that does not make the price lower? Oh. A coupon for 0 yen!

**Sora**: And if the price is already 0, it cannot get lower than that.

**Haru**: +👏

**Sora**: :wow:

**Sora**: But both of my tests passed.

::: unpin
:::

## 4. Say what is true

**Haru**: So let's change the claim to something that is always true. Not "it gets lower", but?

**Sora**: "It never gets higher"!

```lean
theorem never_higher (price off : Nat) :
    discounted price off ≤ price := by
  unfold discounted
  omega
```

**Haru**: `≤` means "less than or equal to". This time Lean says nothing. When Lean says nothing, you passed.

**Sora**: So now I know it for every price and every discount from 0 up.

**Haru**: If there is a mistake in a proof, Lean does not accept it.
It does not matter who wrote the proof. Lean checks it.

**Haru**: You can [run the Lean examples in your browser](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fchats.lean), with nothing to install. It includes the code Lean accepts from [chat 10 (tests and proofs)](test-and-proof.md), [chat 11 (reading Lean theorems)](reading-lean.md) and [chat 12 (what is proved)](what-is-proved.md).

::: summary What Sora learned
- A test covers what you tried. A proof covers every case that its claim speaks of.
- Lean is a tool that checks a proof by machine.
- When you try to prove something, you can find a wrong belief that every test let through.
:::

**Sora**: Wait. What if I use a coupon for 300 yen on something that costs 100 yen?

**Haru**: Good question. Ruby says `-200`, and Lean says `0`.

**Sora**: Different answers!?

**Haru**: There is an important lesson in that. We come back to it in [chat 12 (what is proved)](what-is-proved.md).
Before that, let's read one more theorem in [the next chat](reading-lean.md).
