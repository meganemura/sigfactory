---
title: "sigfactory Case 2: Prove how types are taken back"
---

::: summary In this chat
[Chat 11 (reading Lean theorems)](reading-lean.md) had two promises: nothing is left over, and nothing is lost. We show in Lean that the rounds always end, and that both promises hold when they do.
:::

## 1. Two that hold each other

**Haru**: Say there is a gem that folds paper for gifts. The type of each method relies on another method.

::: pin
```mermaid
flowchart TB
  P["press"] -->|"relies on"| C["crease"]
  C -->|"relies on"| F["fold (gone)"]
  L["left"] -->|"relies on"| R["right"]
  R -->|"relies on"| L
```
:::

**Haru**: The app replaced `fold`, so the type of `fold` is gone. What about the rest?

**Sora**: Round 1 removes `crease`, and round 2 removes `press`. `left` and `right`... they rely on each other.

**Sora**: Is it right to keep them? "I am here because you are here." That is all they say.

**Haru**: They can stay. Each contract has premises of its own, such as "the code of the method is the code we checked".
A type with a broken premise is not on this list in the first place.

**Sora**: So what do we decide here?

**Haru**: Only "is what it relies on still here?" For `left` and `right`, it is.

**Haru**: So the theorem in this chat does not say that a type is really right. It speaks only about how types are taken back.

::: unpin
:::

## 2. Does it end?

**Haru**: Repeat the `step` of [chat 11 (reading Lean theorems)](reading-lean.md) until nothing changes. That is `run`.

::: pin
```lean
def run (rows : List Row) :
    List Row :=
  if (step rows).length < rows.length
  then run (step rows)
  else rows
termination_by rows.length
```
:::

**Sora**: "If a `step` made the list shorter, go again. If not, stop."

**Sora**: What is the last line?

**Haru**: "It always ends, and the reason is the length of the list." Lean does not simply accept a function that might run forever.

**Sora**: A `step` only removes, so the list gets shorter each time we go on. It cannot get shorter than 0... so it has to end!

**Haru**: +🎉

**Haru**: This is what it gives. `start` holds the four types that are there after `fold` is gone.

```lean
#eval names (run start)
-- ["left", "right"]
```

::: unpin
:::

## 3. Name the promise

**Haru**: Let's give the first promise, "nothing is left over", a name.

::: pin
```lean
def Closed (rows : List Row) : Prop :=
  ∀ r ∈ rows, ∀ n ∈ r.needs,
    n ∈ names rows
```
:::

**Sora**: It has the form of `nothing_left_over` in [chat 11 (reading Lean theorems)](reading-lean.md). "For each type on the list, everything that it relies on is on the list."

**Haru**: `Prop` is the type of a claim. `Closed` means that nothing on the list relies on something outside.

**Sora**: `left` and `right` together are closed.

**Haru**: And `left` alone?

**Sora**: `right` is missing, so no.

**Haru**: What about the empty list?

**Sora**: That is the one that caught me in [chat 11 (reading Lean theorems)](reading-lean.md)! There is nothing to complain about, so it is closed.

**Haru**: +👍

::: unpin
:::

## 4. The largest answer

**Haru**: That is why we need the second promise. We can say "nothing is lost" like this.

**Haru**: There can be more than one closed way to keep types. In our example, "keep nothing" is one, and "`left` and `right`" is another.
The answer of `run` is the largest of them.

::: pin
```lean
theorem run_is_greatest
    (rows : List Row) :
    Closed (run rows) ∧
    run rows ⊆ rows ∧
    ∀ good, good ⊆ rows →
      Closed good →
      good ⊆ run rows
```
| You see | You read |
| --- | --- |
| `Closed (run rows)` | The answer is closed |
| `∧` | And |
| `run rows ⊆ rows` | The answer is chosen from the first list |
| `good ⊆ rows` | For any choice `good` from the first list |
| `Closed good →` | If it is closed |
| `good ⊆ run rows` | All of it is in the answer |
:::

**Sora**: The first line is "nothing is left over". The end is "nothing is lost". What is the middle one?

**Haru**: "No type is added that was not on the first list." Without it, an answer with a type that nobody handed over would pass too.

**Sora**: So "a type that could stay" means "a type that is in some closed choice".

**Haru**: :ok:

**Haru**: Only one set of types meets all three. So this settles what "the result of taking types back" is.

::: unpin
:::

## 5. Why is nothing lost?

**Sora**: How do you prove that nothing is lost?

**Haru**: You only have to think about one round. Say `good` is a closed choice, and all of it is on the list now. Does a `step` remove a type of `good`?

**Sora**: Whatever a type of `good` relies on is in `good` too. So it is on the list now. So... it stays!

```lean
theorem step_keeps
    (rows good : List Row)
    (from_rows : good ⊆ rows)
    (closed : Closed good) :
    good ⊆ step rows
```

**Haru**: If one round does not remove it, no number of rounds does. These are the dominoes of [a contract](prove-a-contract.md) again.

**Sora**: For four types or ten thousand, whatever they rely on.

**Haru**: You could not write a test for every shape. This one claim covers them all.

## 6. What the real one adds

**Haru**: [The real theorem](https://github.com/meganemura/sigfactory/blob/main/verification/lean/Withdrawal.lean) has one more condition to stay.

**Sora**: I remember it from [chat 11 (reading Lean theorems)](reading-lean.md). "No other definition answers first."

**Haru**: Right. If a method of the same name in a module answers first, then the type of that one has to be there too, and it has to be the same type.
With that condition, the answer is still the largest. That is proved as well.

**Haru**: Let's also be clear about what the theorem does not say.

::: pin
| Outside the theorem | What we have instead |
| --- | --- |
| Is the type of a contract right? | A proof for many of the contracts, and runs of the real thing |
| Was the first list built correctly? | Another proof, and tests. See the next chat |
| Does our Ruby code do the same as `run`? | See the next chat |
:::

**Sora**: Isn't the third one important? A Ruby program takes the types back.

**Haru**: Exactly. The `run` that we proved in Lean does not run in your app.

::: unpin
:::

::: summary What Sora learned
- The rounds always end, because the list gets shorter each time we go on. Lean checks that reason too.
- The answer is the largest closed list, with no type that was not on the first list. That gives both promises: nothing left over, and nothing lost.
- It holds even when types rely on each other in a circle. But it does not say that the types themselves are right.
:::

**Sora**: So what if the Ruby program is wrong?

**Haru**: In [the next chat](check-the-answer.md), we check its answers.
