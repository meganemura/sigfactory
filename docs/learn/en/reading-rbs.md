---
title: "RBS · Chat 3: Read some RBS"
---

::: summary In this chat
We read the RBS of a shopping basket. When you know `?` and `untyped`, you can read everything in the later chats.
:::

## 1. Line by line

**Haru**: This is the RBS of a shopping basket. Try to read it.

::: pin
```rbs
class Basket
  attr_reader items: Array[Item]
  attr_reader note: String?
  attr_reader status: "pending" | "paid"

  def initialize: () -> void
  def empty?: () -> bool
  def add: (Item item, ?Integer count) -> void
  def extra: () -> untyped
end
```
:::

**Sora**: `empty?` takes nothing, and returns a `bool`.

**Haru**: +👍

**Sora**: `items` is `Array[Item]`. An array with items in it?

**Haru**: Correct. The brackets hold the type of what is inside.

**Sora**: What is the bar in `status`?

**Haru**: Read it as "or". It is one of two strings, `"pending"` or `"paid"`.
You can also put types there, as in `Integer | String`.

**Sora**: And `?Integer` in `add` means "maybe an integer"?

**Haru**: Close. A `?` in front means that you can leave the argument out.
`void` means "do not use the return value".

**Sora**: `note` has a `?` at the end.

**Haru**: That one is the most important sign of all. Let's look at it next.

::: unpin
:::

## 2. A ? at the end means it may be nil

**Haru**: `String?` means "a string or `nil`". It is short for `String | nil`.

**Sora**: Right, not everyone writes a note.

**Haru**: What about this code? It puts the note in capital letters.

```ruby
basket = Basket.new
basket.note.upcase
```

**Sora**: With no note, that is `nil.upcase`. It fails!

```
lib/gift.rb:2:12: [error]
Type `(::String | nil)` does not have
method `upcase`
```

**Sora**: Steep says the same: "a string or `nil`" has no `upcase`.

**Haru**: There are two ways to fix it. Both say what happens with `nil`.

```ruby
basket.note&.upcase

note = basket.note
note.upcase if note
```

**Haru**: Steep reads `if note`, and understands that `note` is not `nil` there.

## 3. untyped means "I do not know"

**Sora**: And the last one, `untyped`?

**Haru**: It means that the type is not known. Nobody has said what comes back.

**Sora**: What if I make a typo, like `basket.extra.nmae`?

**Haru**: Steep says nothing. It does not know the value, so it cannot say that this is wrong.

**Sora**: So nobody checks the code that touches `untyped`.

**Haru**: Right. And a value that you take out of an `untyped` value is `untyped` too. Nobody checks what comes after it either.

**Sora**: I’ve seen `?` in TypeScript. Does it mean I can leave something out?

**Haru**: Yes, when it comes before a parameter type. After a type, as in `String?`, it’s closer to TypeScript’s `string | null`.

**Sora**: And is `untyped` like `any`?

**Haru**: Pretty close. Keeping the types in another file is also like using a `.d.ts` file in TypeScript.

**Haru**: `untyped` is easy to write. But the more you have, the fewer mistakes a type checker finds. It comes back in every chat from here on.

## 4. Who writes it?

**Sora**: I think I can read RBS now. Maybe I will write some for my Rails app.

**Haru**: Say your customers table has one column called `name`.
How many methods would you write in RBS for it?

**Sora**: `name` to read it, and `name=` to write it. Two?

**Haru**: Rails gives you many more. In the RBS that sigfactory writes, it is 20.

```rbs
def name: () -> String
def name=: (String) -> String
def name_changed?: (?from: String?, ?to: String?) -> bool
def name_was: () -> String?
```

**Haru**: These are some of them. They tell you if the name changed since the last save, what it was before, and so on.

**Sora**: 20 for one column! And I would write that for each new column?

**Haru**: When a person writes all this, sooner or later something is missing or out of date.

**Haru**: So let a machine write what a machine knows. That is sigfactory.

::: summary How to read RBS
| You see | You read |
| --- | --- |
| `(A) -> B` | Takes an `A` and returns a `B` |
| `A?` | `A` or `nil` (a `?` at the end) |
| `A \| B` | `A` or `B` |
| `Array[A]` | An array of `A` |
| `?A` | An argument you can leave out (a `?` in front) |
| `void` | Do not use the return value |
| `untyped` | Not known, so not checked |
:::

**Sora**: :ok:

**Haru**: RBS has more to say than this. The [extra chats](bot-and-top.md) are about that, and they can wait.

**Haru**: Let's put it in your own app, in [the next chat](your-app.md).
