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
| Campfire | 869 / 1,529 | 56.8% |
| CodeTriage | 448 / 670 | 66.9% |
| Lobsters | 1,073 / 1,621 | 66.2% |
| Writebook | 651 / 882 | 73.8% |

**Haru**: This [official measurement](https://github.com/meganemura/sigfactory/blob/8a91dc82c1a66c8ac10969a9fd42989a13965b0a/generation.jsonl) is from 1 January 2027 (Japan time), at commit [4b90dd0](https://github.com/meganemura/sigfactory/commit/4b90dd0d5b4ad302d0dba2542a3f095823e4d6ec). The table uses official figures. On the [project page](../), newer figures marked preliminary still await review.

**Sora**: Does that mean we know the class in all 651 places in Writebook?

**Haru**: No. In 66 places we know which methods a value needs to answer. An interface lists those methods. Another 70 results are marked `void`, which tells callers to ignore them. Both groups are already in the 651.

**Sora**: Do tests count too?

**Haru**: This table covers only app code. In tests we count calls, including those in examples and setup blocks. In `order.save`, the receiver is `order`. Can we tell which class it belongs to? The [project page](../#generation) shows that share separately.

## 2. What the table leaves out

**Sora**: If an agent writes a type for the price, does the percentage go up?

**Haru**: This table only counts what sigfactory generated at that commit. A type an agent writes is a promise that only values of that type will appear there. Suppose the agent writes `Integer` because a form converts the price from text to an integer. If sigfactory cannot verify that conversion, someone needs to check the assumption.

**Sora**: How many assumptions would I have to read?

**Haru**: That has no official measurement yet. And a high percentage alone cannot tell you whether the warnings are useful. Try a change you understand and read each warning.

**Sora**: [What would make it useful?](the-road.md)
