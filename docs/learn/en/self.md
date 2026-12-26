---
title: "More RBS · Extra 4: Return self"
---

::: summary In this chat
You can call `add` on a basket again and again, because `add` returns the basket itself. We look at why its RBS says `self`, and not the name of the class.
:::

## 1. A chain

**Sora**: I made a basket where you can chain the `add` calls.

::: pin
```ruby
# lib/basket.rb
class Basket
  def initialize
    @items = []
  end

  def add(item)
    @items << item
    self
  end
end

class GiftBasket < Basket
  def wrap(color)
    @color = color
    self
  end
end
```
:::

```ruby
Basket.new.add("mug").add("tea")
```

**Haru**: `add` ends with `self`, the basket itself, so you can call `add` again. What is its RBS?

**Sora**: It returns the basket, so `Basket`.

```rbs
def add: (String item) -> Basket
```

## 2. A subclass gets stuck

**Haru**: Now fill a gift basket, and wrap it.

```ruby
GiftBasket.new.add("mug").add("tea").wrap("red")
```

```
Type `::Basket` does not have method `wrap`
```

**Sora**: Huh? When I run it, it does get wrapped.

**Haru**: Yes, because what really comes back is a `GiftBasket`.
But the RBS says "`add` returns a `Basket`".

**Sora**: So for Steep, it turns into a plain basket as soon as it goes through `add`.

**Haru**: Write this instead.

```rbs
def add: (String item) -> self
```

**Haru**: In RBS, `self` means "the same type as the object you call it on". `add` on a plain basket returns a `Basket`, and `add` on a gift basket returns a `GiftBasket`.

**Sora**: The error is gone!

::: big
The type of what
you call it on
:::

## 3. A wrong self is found

**Sora**: What if `add` returned a new basket? Say it ends with `Basket.new` and not with `self`.

**Haru**: Try it.

```
lib/basket.rb:7:6: [error]
Cannot allow method body have type
`::Basket` because declared as
type `self`
```

**Sora**: But `Basket.new` is a basket too.

**Haru**: Think of calling `add` on a gift basket.

**Sora**: Oh! It should return a `GiftBasket`, and a plain basket comes back.

**Haru**: So it is not `self`. In that case, write `-> Basket`.

::: unpin
:::

::: note
`self` is the type of the object you call the method on. For a class method such as `Basket.build`, that object is the class `Basket` itself. To return "an object made from this class", write `instance`.
:::

**Haru**: One more thing. Look at the RBS of `dup`.

```rbs
def dup: () -> self
```

**Sora**: `dup` makes a copy. It doesn't return the object itself, and still it says `self`?

**Haru**: `self` in RBS is about the type. It means "of the same type", not "the same object". A copy has the same type, so this is right.

## 4. You can read it all

**Haru**: Now a test. Read the RBS of `tap`.

```rbs
def tap: () { (self) -> void } -> self
```

**Sora**: It takes no arguments, and a block. The block gets something of the same type as the object you call it on.
What the block returns is not used. And `tap` returns that same type again.

**Haru**: +👏

**Sora**: That's why you can put it in the middle of a chain to look inside.

```ruby
[1, 2].tap { |list| puts list.size }.push(3)
```

**Haru**: When you write a return type, ask what the caller should do with it.

| The caller should | Write |
| --- | --- |
| go on with an object of the same type | `self` |
| not use it | `void` |
| get an object of one class | the name of that class |

::: summary What Sora learned
- `self` means "the same type as the object you call it on". On a subclass, it is the subclass.
- With the name of the class, you cannot go on to the methods that only a subclass has.
- It need not be the same object. The copy from `dup` is `self` too.
:::

**Sora**: Can a type say even more?

**Haru**: It can say what is at each place of an array. See [the next chat](tuples-and-records.md).
