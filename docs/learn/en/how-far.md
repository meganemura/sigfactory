---
title: "The road · Chat 13: How far is it today?"
---

::: summary In this chat
This chat shows in numbers how far sigfactory is today.
Unless it says otherwise, a number was measured on 24 December 2026 (Japan time), at sigfactory's commit [3a77dd4](https://github.com/meganemura/sigfactory/commit/3a77dd4da542f0a16a6f36ee28d4aa3affde90a3).
:::

::: note
If you started here: `untyped` marks a type that is not known ([chat 3](reading-rbs.md)).
A contract is the rule for the type of a method of Rails or a gem ([chat 7](rails-methods.md)).
:::

## 1. The goal

**Sora**: When is sigfactory finished?

**Haru**: There are three goals. They were written anew on 26 December.

::: pin
1. **Be useful.** The number of false findings is 0, and a tool can safely rename 90% of the names that the app is free to change.
2. **Give every place a type.** sigfactory finds the types that the code shows. A coding agent writes the rest. Such a type is a promise that nothing else comes there.
3. **Take little on trust.** List every line where a promise can break, close what can be closed, and leave a short list for a person to read.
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
These numbers are with four switches on: types for your own code (`infer_types`), views (`check_templates`), tests (`check_tests`), and migrations (`check_db`).

::: pin
| | CodeTriage | Lobsters | Writebook |
| --- | ---: | ---: | ---: |
| Names you can rename | 72% | 62% | 75% |
| True findings | 38 | 44 | 14 |
| False findings (outside tests) | 12 | 31 | 11 |
| False findings (in tests) | 0 | 5 | 4 |
| Findings with no verdict yet | 30 | 49 | 10 |
:::

**Haru**: The percentage counts only names that you are free to change. Names that Ruby or Rails decides, such as `initialize`, are not in it.

::: note
Some of the names you can rename still leave something for a person to look at, such as "the same word is in a string here". On Lobsters, that is 159 of the 395 names.
:::

**Sora**: That is a lot of false findings. On Writebook there are more of them than true ones.

**Haru**: Yes. We read the code for each finding and sort it, so we see the bad part too.

**Sora**: What does "no verdict yet" mean?

**Haru**: Either we read it and could not decide, or we have not read it yet. If we counted those as true, the numbers would look better than they are.

::: note
There are also findings that ask you to write a type somewhere: 26 on CodeTriage, 60 on Lobsters, and 10 on Writebook.
:::

**Sora**: What do the true ones look like?

**Haru**: The code uses the result of `find_by`, which may find nothing, with no check. Or it calls a URL helper that does not exist. Things like that.

::: unpin
:::

**Sora**: How do you measure the second goal?

**Haru**: We count the places in the app's code that can have a type: what a method returns, its arguments, and instance variables.

::: pin
| | CodeTriage | Lobsters | Writebook |
| --- | ---: | ---: | ---: |
| **With a type** | **59%** | **54%** | **64%** |
| A class or the like | 282 | 548 | 399 |
| Only an `interface` | 48 | 195 | 77 |
| `void` | 66 | 138 | 86 |
| All places | 670 | 1,621 | 882 |
:::

**Sora**: So about six in ten have a type.

**Haru**: Yes. The nearer to 100%, the better. The rest is still `untyped`.

**Haru**: The `interface` ones are from chat 9. They do not tell us a class, so the table has a line for them.
`void` marks a method whose result nobody uses ([extra 2 on RBS](anything.md)). It has a line of its own too.

**Haru**: We aim for 100%, but only with types that are true. Types written only to raise the number would mean nothing.

::: note
This table was measured on the same day, at sigfactory's commit [73dae12](https://github.com/meganemura/sigfactory/commit/73dae1239ea3cb97e81527778fc0368e475605c7), with `infer_types` on. "A class or the like" also counts an argument that can be anything (`top`). Methods that Rails makes, such as the ones for columns, are not in it.
:::

::: unpin
:::

## 4. If you want to use it

**Sora**: So can I put it in my app?

**Haru**: With all four switches off, it prints 75, 161, and 16 lines for the three apps.
By default, the switches for views and migrations are on, so what you would see is a little different.
We did not sort those into true and false. But expect false ones among them.

**Haru**: Most findings about code that is already there go into the baseline. Day to day, you see only the ones about new code.

**Haru**: So run it on your own machine first, and see if what it finds is useful to you. CI can wait.

**Sora**: Is it slow?

**Haru**: On Lobsters, with the fast type checker `scarp`, the first run took a little over 30 seconds, and a second run right after it took about 20. That is from [the journal of 22 December](https://github.com/meganemura/sigfactory/blob/main/docs/research/2026-12/22.md#why-did-sigfactory-check-get-slower).
Without `scarp`, or with more files to check, it takes longer.

## 5. The numbers of the proofs

**Sora**: What about the proofs?

**Haru**: These numbers alone are from 23 December ([91cb041](https://github.com/meganemura/sigfactory/commit/91cb041e9d0f3c01c6931b9a0ddc07824db2be7d)). The RBS of the sample shop app has 12,263 methods.

**Sora**: For a small sample?

**Haru**: It also holds the classes of the gems that the app uses.

**Haru**: Contracts gave the types of 1,364 of them, about 11%. We checked that every one of those is in the RBS as it was chosen.
Whether those types match what the real Rails does is a separate question.

**Sora**: And the others?

**Haru**: Some have types from columns and associations, and some are still `untyped`. Counting the contracts too, about 3 in 10 methods have a return type.

::: big
Show what
is missing
:::

**Haru**: The newest numbers are always on [the project's page](../). A number that we could not measure is never written as 0.

::: summary What Sora learned
- The goals are 0 false findings, 90% of the names safe to rename, a type in every place, and a short list of what those types take on trust. The last one has no number yet.
- Today 62% to 75% of the names can be renamed. Some findings are still false.
- If you want to use it, try it on your own machine first. Most findings about old code go into the baseline.
:::

**Sora**: What will you do about the names that you cannot rename?

**Haru**: [The last chat](the-road.md) shows the road from here.
