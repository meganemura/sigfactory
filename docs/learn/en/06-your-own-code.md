---
title: "How it works · Chat 6: Types for your own code"
---

::: summary In this chat
In chat 3, Sora wrote the RBS of a class by hand. This time sigfactory finds the types in the code, so nobody has to write them.
:::

## 1. Start with what you know

**Sora**: I wrote a class that makes a note for a gift.

::: pin
```ruby
class GiftNote
  def initialize(order)
    @order = order
    @lines = 0
  end

  def title = "Gift note"
  def width = title.length
  def wide? = width > 20
  def memo = JSON.parse(@order.note)
end
```
:::

**Haru**: With only the skeleton from chat 4, every result is `untyped`.
But you can tell some of them from the code.

**Sora**: `title` is a string!

**Haru**: Yes. And `width`?

**Sora**: It is the length of `title`, so it is a number. Oh, I know that because I knew `title` first.

**Haru**: And next?

**Sora**: `wide?` compares numbers, so it is `true` or `false`.

::: big
Know one,
and you know the next
:::

**Haru**: sigfactory does the same.
It writes the types it knows, and asks the type checker again, until nothing new comes out.

```rbs
class ::GiftNote
  @lines: ::Integer
  def title: () -> ::String
  def width: () -> ::Integer
  def wide?: () -> bool
  def memo: () -> untyped
end
```

**Haru**: I left out the part about blocks, to keep it short.

**Sora**: Only `memo` is `untyped`.

**Haru**: Nobody knows what is in the JSON until the app reads it. The code does not say, so sigfactory does not say either.

::: unpin
:::

## 2. Traps

**Sora**: This looks easy now. If the code says `@size = 1`, then `@size` is a number, right?

**Haru**: What about this one?

```ruby
class Box
  attr_accessor :size
  def initialize = @size = 1
end
```

**Sora**: A number... no! Anyone can write `box.size = "L"`.

**Haru**: Correct. So sigfactory leaves `@size` as `untyped`.
With `attr_reader`, nobody can write it that way, and sigfactory says it is a number.

**Sora**: I guess Ruby has more surprises like this.

**Haru**: Many. A `next` that ends a block early, a method that is defined again later, a `send` that calls a method by name.

**Haru**: So the rules are not a list of dangerous code to refuse.

**Sora**: Why not?

**Haru**: If we forget to list something, it gets through.
The rules list the code that we checked to be safe. Anything else is `untyped`.

::: big accent
If we do not know it,
it does not pass
:::

## 3. Collect the failures

**Sora**: You can still miss something.

**Haru**: Yes. So we keep every example that sigfactory got wrong.

**Haru**: Each one is small: "This Ruby returns `"s"`, but sigfactory wrote a number."
We call it a **probe**.

**Sora**: A collection of failures.

**Haru**: Each change to sigfactory runs all of them again. If an old hole opens, CI stops.

**Sora**: +👏

## 4. Still off at first

**Haru**: This part has a switch.

```ruby
# config/sigfactory.rb
Sigfactory.types_from_bodies = true
```

**Sora**: It is not on from the start?

**Haru**: Not today. With it on, you get more types, and sigfactory can check code that it could not see before.
But it also says more often that correct code is wrong.

**Sora**: So being right comes before being useful early.

**Haru**: Yes. We are fixing the causes one at a time.

::: summary What Sora learned
- Types in your own code come one after another, from what is already known.
- Only code that was checked to be safe gets a type. Anything else is `untyped`.
- Each failure becomes an example that runs on every change.
- This part is still off at first.
:::

**Sora**: But a collection of failures does not show that no hole is left.

**Haru**: It does not. That is why [the next chat](07-lean.md) is about proofs.
