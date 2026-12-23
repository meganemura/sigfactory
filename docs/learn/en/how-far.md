---
title: "The road · Chat 13: How far is it today?"
---

::: summary In this chat
This chat shows in numbers how far sigfactory is today.
Unless it says otherwise, a number was measured on 22 December 2026 (UTC), at sigfactory's commit [4ed88dc](https://github.com/meganemura/sigfactory/commit/4ed88dc85fedb327e800cad078972e7bc0dccfdb).
:::

::: note
If you started here: `untyped` marks a type that is not known ([chat 3](reading-rbs.md)).
A contract is the rule for the type of a method of Rails or a gem ([chat 7](rails-methods.md)).
:::

## 1. The goal

**Sora**: When is sigfactory finished?

**Haru**: There are three goals.

::: pin
1. **Say nothing false.** The number of false findings is 0.
2. **Leave almost nothing for a person to write.** With only the types from sigfactory, a tool can safely rename 90% of the app's methods.
3. **Leave as little `untyped` as possible.** Write all that is known about a value, and no more than that.
:::

**Sora**: Rename? I thought this was a tool to find mistakes.

**Haru**: Finding mistakes and renaming need the same thing: to know which method a call reaches.

**Haru**: To find a mistake, it helps to know one call.
To rename a method, you have to know **every** call.

**Sora**: So it is the hardest test.

**Haru**: +👍

::: unpin
:::

## 2. Try a rename

**Haru**: There is another tool called [tydy](https://github.com/meganemura/tydy). In its sample, I asked it to rename `Item#total` (the method `total` of `Item`) to `price_total`. It changed the definition, the calls, and the RBS together.

**Sora**: How is that different from search and replace?

**Haru**: `Box` has a `total` too. A search cannot tell which `total` is which.

**Sora**: That is scary.

**Haru**: Then I tried another method, and it refused.

```ruby
def loose(thing)
  thing.label
end
```

**Haru**: The sample has a class `Line` with a method `label`. `thing` is `untyped`, so this code may call it. So tydy does not rename `Line#label`.

**Sora**: The same idea again. If you do not know, do not do it.

**Haru**: So the less `untyped` there is, the more names you can change safely.

## 3. The numbers today

**Haru**: We measure on three real Rails apps whose code anyone can read.
These numbers are with three switches on: types for your own code (`infer_types`), views (`check_templates`), and tests (`check_tests`).

::: pin
| | CodeTriage | Lobsters | Writebook |
| --- | ---: | ---: | ---: |
| Names you can rename | 69% | 62% | 71% |
| True findings | 28 | 16 | 1 |
| False findings (outside tests) | 18 | 23 | 13 |
| False findings (in tests) | 35 | 79 | 23 |
| Findings with no verdict yet | 59 | 287 | 101 |
:::

**Haru**: The percentage counts only names that you are free to change. Names that Ruby or Rails decides, such as `initialize`, are not in it.

::: note
Some of the names you can rename still leave something for a person to look at, such as "the same word is in a string here". On Lobsters, that is 159 of the 395 names.
:::

**Sora**: There are more false findings than true ones!

**Haru**: Yes. We read the code for each finding and sort it, so we see the bad part too.

**Sora**: What does "no verdict yet" mean?

**Haru**: Either we read it and could not decide, or we have not read it yet. If we counted those as true, the numbers would look better than they are.

::: note
There are also findings that ask you to write a type somewhere: 26 on CodeTriage, 51 on Lobsters, and 7 on Writebook.
:::

**Sora**: What do the true ones look like?

**Haru**: The code uses the result of `find_by`, which may find nothing, with no check. Or it calls a URL helper that does not exist. Things like that.

::: unpin
:::

**Sora**: How do you measure the third goal?

**Haru**: We count the places in the app's code that can have a type: what a method returns, its arguments, and instance variables.

::: pin
| | CodeTriage | Lobsters | Writebook |
| --- | ---: | ---: | ---: |
| A class or the like | 147 | 358 | 158 |
| Only an `interface` | 43 | 169 | 59 |
| Still `untyped` | 485 | 1,096 | 647 |
:::

**Sora**: About 7 in 10 are still `untyped`.

**Haru**: Yes. The `interface` ones come from the experiment of chat 9. They do not tell us a class, so we count them apart.

**Haru**: This goal has no number to reach yet. Types written only to raise the count would mean nothing.

::: note
This table was measured on 23 December 2026, at sigfactory's commit [f67d29e](https://github.com/meganemura/sigfactory/commit/f67d29e5169b62dddbfa8f40e148fbec7f5370b6), with `infer_types` and the experiment of chat 9 on. Methods that Rails makes, such as the ones for columns, are not in it.
:::

::: unpin
:::

## 4. If you want to use it

**Sora**: So can I put it in my app?

**Haru**: With all three switches off, it prints 66, 155, and 20 lines for the three apps.
By default, only the switch for views is on, so you would see a few more.
We did not sort those into true and false. But expect false ones among them.

**Haru**: Most findings about code that is already there go into the baseline. Day to day, you see only the ones about new code.

**Haru**: So run it on your own machine first, and see if what it finds is useful to you. CI can wait.

**Sora**: Is it slow?

**Haru**: On Lobsters, with the fast type checker `scarp`, the first run took a little over 30 seconds, and a second run right after it took about 20. That is from [the journal of 22 December](https://github.com/meganemura/sigfactory/blob/main/docs/research/2026-12/22.md#why-did-sigfactory-check-get-slower).
Without `scarp`, or with more files to check, it takes longer.

## 5. The numbers of the proofs

**Sora**: What about the proofs?

**Haru**: The RBS of the sample shop app has 12,144 methods.

**Sora**: For a small sample?

**Haru**: It also holds the classes of the gems that the app uses.

**Haru**: Contracts gave the types of 1,349 of them, about 11%. We checked that every one of those is in the RBS as it was chosen.
Whether those types match what the real Rails does is a separate question.

**Sora**: And the others?

**Haru**: Some have types from columns and associations, and some are still `untyped`. Counting the contracts too, about 3 in 10 methods have a return type.

::: big
Show what
is missing
:::

**Haru**: The newest numbers are always on [the project's page](../). A number that we could not measure is never written as 0.

::: summary What Sora learned
- The goals are 0 false findings, 90% of the names safe to rename, and as little `untyped` as possible.
- Today 6 or 7 names in 10 can be renamed. There are still more false findings than true ones.
- If you want to use it, try it on your own machine first. Most findings about old code go into the baseline.
:::

**Sora**: What will you do about the other 3 or 4 in 10?

**Haru**: [The last chat](the-road.md) shows the road from here.
