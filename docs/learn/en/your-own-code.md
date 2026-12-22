---
title: "How it works · Chat 8: Types for your own code"
---

::: summary In this chat
In chat 5, Sora wrote the RBS of a class by hand. This time sigfactory finds the types in the code, so nobody has to write them.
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
  def config = JSON.parse(File.read("gift.json"))
end
```
:::

**Haru**: With only the skeleton from chat 6, every return value is `untyped`.
But you can tell some of them from the code.

**Sora**: `title` is a string!

**Haru**: Yes. And `width`?

**Sora**: It is the length of `title`, so it is a number. Oh, I know that because I knew `title` first.

**Haru**: And next?

**Sora**: `wide?` compares numbers, so it is `true` or `false`.

::: big
Know one,
know the next
:::

**Haru**: sigfactory does the same.
It writes the types it knows, and asks the type checker again, until nothing new comes out.

```rbs
class ::GiftNote
  @lines: ::Integer
  def title: () -> ::String
  def width: () -> ::Integer
  def wide?: () -> bool
  def config: () -> untyped
end
```

**Haru**: I left out the parts that do not matter here.

**Sora**: Only `config` is `untyped`.

**Haru**: Nobody knows what is in the file until the app reads it. The code does not say, so sigfactory says that it does not know.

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

**Sora**: Why not say that the `"L"` is the mistake?

**Haru**: In a language where people write the types, that is right. The author said what they meant.
But in Ruby code with no types, somebody may put `"L"` there, and it may work well.

**Sora**: So you do not want to say that working code is wrong.

**Sora**: I guess Ruby has more surprises like this.

**Haru**: Many. Another file can define the same method again. `send("size=", "L")` calls a method by a name in a string.

**Haru**: So when we teach sigfactory a new rule, we do not list the dangerous code and refuse it.

**Sora**: Why not?

**Haru**: If we forget to list something, it gets through.
A new rule lists the code that we checked to be safe. Anything else is `untyped`.
Some of the older rules still list the dangerous forms.

::: big accent
Not known?
It does not pass
:::

## 3. Collect the failures

**Sora**: You can still miss something.

**Haru**: Yes. So we keep every example that sigfactory got wrong.

**Haru**: Each one is small: "This Ruby returns `"s"`, but sigfactory wrote a number."
We call it a **probe**.

**Sora**: A collection of failures.

**Haru**: Each change to sigfactory runs all of them again. If an old hole opens, CI stops.

**Sora**: +👏

## 4. Off by default

**Haru**: This part has a switch.

```ruby
# config/sigfactory.rb
Sigfactory.infer_types = true
```

**Sora**: It is off by default?

**Haru**: Today it is. With it on, you get more types, and sigfactory can check code that it could not see before.
But it also still says, in some places, that correct code is wrong.

**Sora**: So being right matters more than being useful soon.

**Haru**: Yes. We are fixing the causes one at a time.

::: summary What Sora learned
- Types in your own code come one after another, from what is already known.
- A new rule passes only code that was checked to be safe. Anything else is `untyped`.
- Each failure becomes an example that runs on every change.
- This part is still off by default.
:::

**Sora**: But a collection of failures does not show that no hole is left.

**Haru**: It does not. However many examples you collect, they are only what you tried.

**Haru**: To speak about every case, you need another tool. [The next chat](test-and-proof.md) starts with proofs, from zero.
