---
title: "Chat 6: How far along is it?"
---

The last chat is about numbers.
They were measured on 22 December 2026, at sigfactory's commit [0c638d2](https://github.com/meganemura/sigfactory/commit/0c638d21ec9bd10a189e4fe64581546a0313b18a).

## 1. The goal

**Sora**: When is sigfactory finished?

**Haru**: There are two goals.

::: pin
1. **Say nothing false.** The number of false findings is 0.
2. **Leave almost nothing for a person to write.** 90% of the app's methods can be renamed safely.
:::

**Haru**: Names that Ruby or Rails decides, such as `initialize`, do not count. You cannot change those.

**Sora**: Renamed? Not the share of methods with a type?

**Haru**: Types are only the way there. With enough types, you can say, "These are all the places that call this method."

**Haru**: Once you can say that, a tool can change them all together.

## 2. Try a rename

**Haru**: There is a tool called [tydy](https://github.com/meganemura/tydy). In a sample, I asked it to rename `Item#total` to `price_total`. It changed the definition, the calls, and the RBS together.

**Sora**: How is that different from search and replace?

**Haru**: `Box` has a `total` too. A search cannot tell which `total` is which.

**Sora**: That is scary.

**Haru**: Then I tried another method, and it refused.

```ruby
def loose(thing)
  thing.label
end
```

**Haru**: `thing` is `untyped`, so this may call `Line#label`. So tydy does not rename `Line#label`.

**Sora**: The same idea again. If you do not know, do not do it.

**Haru**: +👍

**Haru**: So the less `untyped` there is, the more names you can change safely.

::: unpin
:::

## 3. The numbers today

**Haru**: We measure on three public Rails apps. This is with every switch on.

::: pin
| | CodeTriage | Lobsters | Writebook |
| --- | ---: | ---: | ---: |
| Names you can rename | 66% | 63% | 71% |
| True findings | 26 | 21 | 1 |
| False findings | 53 | 68 | 38 |
| Findings nobody has read yet | 28 | 800 | 64 |
:::

**Sora**: There are more false findings than true ones!

**Haru**: Yes. That is why the switches are off at first.

**Haru**: Two more kinds are not in the table: "cannot decide", and "please write a type here".
And on Lobsters, nobody has read 800 of the findings yet.

**Sora**: You do not count those as true.

**Haru**: No. And a number that we could not measure is never written as 0.

::: unpin
:::

**Sora**: What about the proofs?

**Haru**: In the sample shop app, contracts gave 1,342 types, and the check found every one of them in the RBS.
But sigfactory wrote 11,968 methods in all.

**Sora**: About 11%. What are the others?

**Haru**: Most of them are `untyped`, with only the shape known. That is the work ahead.

::: big
Show what is missing,
in numbers too
:::

**Haru**: The newest numbers are always on [the project's page](../).

## 4. Try it

**Sora**: Can I try it on my app?

**Haru**: Yes. Add it to the development group of your `Gemfile`.

```ruby
group :development do
  gem "sigfactory", require: false
end
```

**Haru**: Then two lines.

```sh
bundle install
bundle exec sigfactory init
```

**Haru**: `init` writes the settings, starts the app, and runs the first check. You need Ruby 3.4 or later.

**Sora**: What should I look at first?

**Haru**: These three.

| Command | What it tells you |
| --- | --- |
| `sigfactory check` | The mistakes it found |
| `sigfactory untyped` | What it does not know, and why |
| `sigfactory stats` | How much has a type |

**Haru**: It is not at 1.0 yet, so it can be wrong. If you see a strange finding, [please tell us](https://github.com/meganemura/sigfactory/issues/new/choose).
It becomes the next probe.

**Sora**: :ok:

::: summary What Sora learned
- The goals are 0 false findings, and 90% of the names safe to rename.
- 63% to 71% of the names can be renamed today. False findings are still there.
- "I do not know" is a good answer. That is true for types, for proofs, and for numbers.
:::

**Haru**: Thank you for reading to the end.

**Sora**: :thanks:

::: note
Read more: [README](https://github.com/meganemura/sigfactory/blob/main/README.md) · [Type rules](https://github.com/meganemura/sigfactory/blob/main/docs/rules/README.md) · [Goals](https://github.com/meganemura/sigfactory/blob/main/docs/goals.md) · [How each number is measured](https://github.com/meganemura/sigfactory/blob/main/docs/metrics.md)
:::
