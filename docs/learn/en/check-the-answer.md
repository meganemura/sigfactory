---
title: "More Lean · Extra 3: Lean checks what Ruby answers"
---

::: summary In this chat
We proved `run`, which is written in Lean. But a Ruby program takes the types back. This chat is about how checking the answer joins the two.
:::

## 1. The program or the answer

**Sora**: Can't you prove the Ruby program itself?

**Haru**: For that, we would have to describe everything Ruby can do in Lean. That is a very large job.

**Haru**: But what did we want in the end?

**Sora**: The right answer.

**Haru**: Then we can leave the program alone, and check the answer that comes out.

::: big
Check
the answer
:::

**Sora**: Like a teacher who marks the result, and does not ask how I got there.

**Haru**: :nod:

## 2. The one who checks

**Haru**: A small function in Lean does the checking.

::: pin
```lean
def accepts (rows : List Row)
    (answer : List String) : Bool :=
  answer.all
    (· ∈ names (run rows)) &&
  (names (run rows)).all
    (· ∈ answer)
```
```lean
#eval accepts start
  ["left", "right"]
-- true
#eval accepts start
  ["left", "right", "press"]
-- false
#eval accepts start []
-- false
```
:::

**Sora**: `answer` is what somebody brings. "Everything in the answer is in the result of `run`, and everything in the result of `run` is in the answer."

**Sora**: If I keep `press`, it is `false`. If I drop everything, it is `false` too.

**Haru**: It does not matter who brings the answer, Ruby or you.

**Haru**: And what do we know when it says `true`? That is a theorem too.

```lean
theorem accepted (rows : List Row)
    (answer : List String)
    (ok :
      accepts rows answer = true) :
    ∀ n, n ∈ answer ↔
      n ∈ names (run rows)
```

**Sora**: What is `↔`?

**Haru**: "If one side holds, so does the other." So the names in the answer are exactly the names in the result of `run`.

**Sora**: And we proved that `run` gives the largest closed list.

**Haru**: Put the two together. An answer that gets `true` has nothing left over and nothing lost.

::: unpin
:::

## 3. Three places

**Haru**: Between a contract and your RBS, sigfactory checks answers in three places.

```mermaid
flowchart TB
  A["Contracts, and the facts of the app"] --> B["1. Choose the first types"]
  B --> C["2. Take types back"]
  C --> D["3. Write the RBS"]
```

::: pin
| Place | What `true` tells us |
| --- | --- |
| 1. Choose | The list has every type whose contract meets its conditions, and no other. Where two contracts type one method, it follows the rule for that |
| 2. Take back | What is left is the largest closed list |
| 3. Write | Each type that is left is written as it was chosen, exactly once |
:::

**Sora**: Does "exactly once" mean that nothing is written twice?

**Haru**: Yes. And a method that has RBS of your own is not written at all. Where a type was taken back, the RBS is the same as without the contract.

**Sora**: So nothing disappears by mistake, and nothing changes on the way.

**Haru**: For the methods that are written directly, yes. A few are written in another form, and those have checks of their own. For an app other than the sample shop, some of those compare only the return type.

::: unpin
:::

## 4. Wrong on purpose

**Sora**: What if the checker says `true` to everything?

**Haru**: The theorem rules that out. With a checker like that, you could not prove `accepted`.

**Sora**: Oh, right.

**Haru**: The danger is somewhere else. Ruby might hand over an empty list.

**Sora**: Empty and empty. That is a perfect match.

**Haru**: So the real test first checks that the list is not empty, and that certain methods are on it.

**Haru**: Then we also hand over answers that are wrong on purpose. For the choosing, these are one type too many, one too few, or a type that is blank.
If one of them gets `true`, the test fails.

::: big accent
Try wrong
answers too
:::

## 5. When, and for whom?

**Sora**: Does Lean check the answer every time I run `sigfactory rbs`?

**Haru**: No. The checking happens where sigfactory is built.
When we change sigfactory, CI makes the RBS of the sample shop app and checks those three places.

**Sora**: So the theorem `accepted` says "for any list". But the answers you checked are...

**Haru**: Only those of the apps that we tried, such as the sample shop app. Lean does not see the answer for your app.

**Sora**: The theorem is about all of them. The checking is one at a time.

::: pin
| | For whom does it hold? |
| --- | --- |
| `run` gives the largest closed list | Any list (proof) |
| An answer that gets `true` is right | Any list (proof) |
| The answer of Ruby got `true` | The apps we tried (test) |
:::

**Haru**: The same Ruby program runs in your app, so a mistake is not likely. But we do not say "it is proved".

**Sora**: I like that you say so.

::: unpin
:::

## 6. What we still trust

**Haru**: Even with the checking, we trust some parts.

- The Ruby code that reads the lists of contracts and facts from an app. Ruby also decides some of the conditions, and hands Lean only the outcome.
- The parser that reads the RBS.
- The part that makes "the RBS without the contract" to compare with.

**Sora**: If the list itself is wrong, checking it well does not help.

**Haru**: Right. Lean cannot see a mistake that was made before the list reached it. So we test that part.

::: note
The real files are the ones for [choosing](https://github.com/meganemura/sigfactory/blob/main/verification/lean/Candidates.lean), [taking back](https://github.com/meganemura/sigfactory/blob/main/verification/lean/Withdrawal.lean), and [writing](https://github.com/meganemura/sigfactory/blob/main/verification/lean/Emission.lean). [selection.rb](https://github.com/meganemura/sigfactory/blob/main/verification/lean/selection.rb) hands them what Ruby did.
:::

::: summary What Sora learned
- Instead of proving a large program, let a small checker look at its answers, and prove the checker.
- When the checker says `true`, the answer is right. That is proved for any list.
- The checking runs where sigfactory is built, on apps such as the sample shop app. It does not run in my app.
- We trust and test the part that makes the lists for the checker.
:::

**Sora**: So far, this was about contracts. What about the methods I write?

**Haru**: In [the next chat](pass-it-on.md), we look at a method that only passes its argument on.
