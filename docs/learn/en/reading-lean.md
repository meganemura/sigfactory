---
title: "Lean · Chat 11: Read a theorem"
---

::: summary In this chat
You do not have to read all of a Lean proof. You read the part that says what is claimed. We read one theorem that sigfactory uses, in a small version.
:::

## 1. Add an "if"

**Sora**: If something is free, it still costs zero after the coupon. Can we ever say the price always drops?

**Haru**: You can, with a condition.

```lean
theorem lower (price off : Nat)
    (some_price : 0 < price)
    (some_off : 0 < off) :
    discounted price off < price := by
  unfold discounted
  omega
```

**Sora**: "If the price is more than 0, and if the discount is more than 0, then the new price is lower."

**Haru**: +👍

**Haru**: Each "if" is a **premise**, and `some_price` is only a name for the first one. The contracts of [chat 7 (Rails methods)](rails-methods.md) have premises too.

**Sora**: What about the coupon for 0 yen?

**Haru**: It does not fit the premise, so the theorem says nothing about it. Not that the price gets lower, and not that it does not.

## 2. Types rely on types

**Haru**: Now to sigfactory. Say the switch `infer_types` from [chat 8 (type inference)](your-own-code.md) is on, and this is in a controller where people choose the color of a gift.

::: pin
```ruby
def gift_params = params.permit(:color)
def red_gift = gift_params.merge(color: "red")

def shop_name = "Mug Shop"
def page_title = shop_name.upcase
```
:::

**Haru**: We know the type of `red_gift` because we know the type of `gift_params`. And how do we know that one?

**Sora**: Because we know the type of `params`.

```mermaid
flowchart TB
  A["red_gift"] -->|"relies on"| B["gift_params"]
  B -->|"relies on"| C["params"]
  D["page_title"] -->|"relies on"| E["shop_name"]
```

**Haru**: In [chat 7 (Rails methods)](rails-methods.md), somebody replaced `params`, and sigfactory took its type back.

**Sora**: Then we no longer know `gift_params`. And after that, `red_gift`.

**Sora**: `page_title` and `shop_name` have nothing to do with it. They can stay.

**Haru**: Perfect. Let's go one step at a time, and remove each type that relies on a type that is gone. We call one round a `step`.

| Round | Types that are left |
| --- | --- |
| `params` is gone | `gift_params` `red_gift` `page_title` `shop_name` |
| 1 | `red_gift` `page_title` `shop_name` |
| 2 | `page_title` `shop_name` |
| 3 | `page_title` `shop_name` |

**Sora**: Round 3 changes nothing.

**Haru**: So we stop there. I replaced `params` in the sample shop app to see it happen. `gift_params` and `red_gift` became `untyped`, and the other two stayed `String`.

**Haru**: For your own code, sigfactory really decides all the types again from the start each time. It removes types round by round for contracts. This example only shows how the removal works.

::: unpin
:::

## 3. Read one theorem

**Haru**: Look at `red_gift` after round 1. It relies on `gift_params`. Is that still there?

**Sora**: No, it is gone. That is why round 2 removed `red_gift`.

**Haru**: By round 3, no type on the list relies on a type that is gone. Can you say that in one sentence?

**Sora**: "When the list stops changing, everything that a type on the list relies on is on the list too."

**Haru**: +🎉

**Haru**: So no type stays on the list when it should be removed. This is how Lean says it.

::: pin
```lean
theorem nothing_left_over (rows : List Row)
    (done : step rows = rows) :
    ∀ r ∈ rows, ∀ n ∈ r.needs,
      n ∈ names rows
```
| You see | You read |
| --- | --- |
| `rows` | The list of types that are left |
| `r.needs` | The names that `r`, one row of the list, relies on |
| `names rows` | The names of the types that are left |
| `∀ … ∈ …` | "For each … in …" |
| `n ∈ names rows` | `n` is one of `names rows` |
:::

**Haru**: A `Row` is one type: its name, and the names it relies on. You can see how `Row` and `step` are written in [this file](https://github.com/meganemura/sigfactory/blob/main/docs/learn/examples/chats.lean).

**Sora**: Whoa. That is a lot of symbols.

**Haru**: It says the same as your sentence. Let's match them one by one.
First, the "if". What is `step rows = rows`?

**Sora**: "Do a `step`, and the list is the same." It is "when the list stops changing"!

**Haru**: Next, `∀ r ∈ rows, ∀ n ∈ r.needs` is "for each type that is left, and each name that it relies on".

**Sora**: And `n ∈ names rows` is "that name is one of the names that are left".

**Sora**: You are right. It says the same thing.

**Haru**: I left the proof out here. It is one line, and you do not have to read it. Lean checks that it is right.

**Haru**: What a person reads is the claim.

**Sora**: What if the claim is the strange part?

**Haru**: Lean does not notice. You get a proof, but of something that you did not mean.
So a person has to read that part with care.

::: unpin
:::

## 4. One more promise

**Haru**: Imagine a bad `step`. It always removes the whole list.

**Sora**: That is terrible.

**Haru**: Does the theorem that we read still hold?

**Sora**: Nothing is left, so "for each type that is left"... there is nothing to complain about. It holds!

**Haru**: So sigfactory proves a second theorem: "a type that could stay is not removed".

::: pin
1. **Nothing is left over.** No type remains when something that it relies on is gone.
2. **Nothing is lost.** No type is removed when it meets every condition to stay.
:::

**Sora**: You need both to get it exactly right.

**Haru**: Contracts rely on each other in the same way. [The real theorems](https://github.com/meganemura/sigfactory/blob/main/verification/lean/Withdrawal.lean) are about the types of contracts, after sigfactory took back types until nothing changed.
Both promises hold for any number of types, however they rely on each other.

**Haru**: "What it relies on is there" is one condition to stay. Another is "no other definition answers first". In [chat 7 (Rails methods)](rails-methods.md), that is what went wrong with `params`.
And these theorems are only about the types of contracts. The types of your own code are not in them yet.

::: unpin
:::

**Haru**: Where a proof is not written yet, Lean code says `sorry`, and Lean warns that it did not check that part. It is an honest mark, a little like `untyped` in RBS.

::: summary What Sora learned
- Read a theorem as "if (the premises), then always (the claim)".
- Lean checks that the proof is right. A person reads whether the claim says what we mean.
- When types are taken back, there are two promises: nothing is left over, and nothing is lost.
:::

**Sora**: I read a theorem! So is all of sigfactory proved?

**Haru**: :question:

**Haru**: Let's make that clear in [the next chat](what-is-proved.md).
