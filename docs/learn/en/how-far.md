---
title: "The road · Chat 13: How far is it today?"
---

::: summary In this chat
What counts as a place with a type? We read one official measurement and ask what it leaves out.
:::

## 1. Count the places

**Sora**: If a method takes a price and returns a receipt, does it have a type?

**Haru**: Count the price and the result separately. If it stores the price in `@price`, that instance variable gets a place of its own too.

**Sora**: So we can know the result and still have a question about the price.

**Haru**: Exactly. Here is a snapshot with inference from the app's code on (`infer_types`, off by default). We divide places with a generated type by all places in the app's own code.

| App | Places with a type | Share |
| --- | ---: | ---: |
| CodeTriage | 146 / 675 | 21.6% |
| Lobsters | 355 / 1,623 | 21.9% |
| Writebook | 157 / 864 | 18.2% |

::: note
[Official run](https://github.com/meganemura/sigfactory/blob/targets/generation.jsonl) on 23 December 2026 (Japan time), commit [ccfd339](https://github.com/meganemura/sigfactory/commit/ccfd339a8f0aeb8b096812738948279a487d3ddd). We left out a partial run. See the [project page](../) for updates. A newer result marked preliminary still awaits review.
:::

**Sora**: Do tests count too?

**Haru**: Yes. The table covers app code. In tests we count calls, including those in examples and setup blocks. In `order.save`, the receiver is `order`. Can we tell which class it belongs to? The [project page](../#generation) shows that share separately.

## 2. What the table leaves out

**Sora**: If an agent writes a type for the price, does the percentage go up?

**Haru**: This table only counts what sigfactory generated at that commit. A type an agent writes is a promise that only values of that type will appear there. We want every place covered, and we need to know which types depend on promises.

**Sora**: How many assumptions would I have to read?

**Haru**: That has no official measurement yet. And a high percentage alone cannot tell you whether the warnings are useful. Try a change you understand and read each warning.

**Sora**: [What would make it useful?](the-road.md)
