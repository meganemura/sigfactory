---
title: "More RBS · Extra 2: Four ways to say anything"
---

::: summary In this chat
Four types can mean "anything": `untyped`, `top`, `void`, and `boolish`. We look at where to write which.
:::

## 1. Take anything

**Sora**: I wrote a method that prints what I pass. The argument can be anything, so I wrote `untyped`.

::: pin
```ruby
# lib/memo.rb
class Memo
  def add(value)
    puts "memo: #{value.upcase}"
  end
end
```

```rbs
class Memo
  def add: (untyped value) -> void
end
```
:::

**Haru**: What does `add(1)` do?

**Sora**: It runs `1.upcase`, and that crashes. But Steep said nothing.

**Haru**: `untyped` means "do not check". Steep does not check what you pass, and it does not check what the method does with `value`.

**Haru**: Change `untyped` to `top`.

```
lib/memo.rb:4:24: [error]
Type `top` does not have method `upcase`
```

**Sora**: Now it finds it!

**Haru**: `top` is the box that takes anything. Nobody knows what is in it, so nobody can say that it has `upcase`.

**Sora**: But `untyped` also meant "nobody knows".

**Haru**: They do different things when nobody knows. `untyped` says "I don't know, so I don't check". `top` says "I don't know, so look before you use it".

::: big
Look before
you use it
:::

**Sora**: So what can I do with a `top` value?

**Haru**: You can put it into a string as it is, with `"#{value}"`. And once you know that it is a string, you can call `upcase`.

::: unpin
:::

```ruby
case value
when String then puts "memo: #{value.upcase}"
else puts "memo: #{value}"
end
```

**Sora**: On the `when String` line, it is surely a string.

**Haru**: +👍

## 2. Do not use this

**Haru**: Next, "anything" as a return value. That is `void`, from chat 3.

**Sora**: "Do not use the return value." What if I use it?

```ruby
result = Memo.new.add("milk")
result.size
```

```
Type `void` does not have method `size`
```

**Sora**: It stops me. But `add` ends with `puts`, so it returns `nil`. Why not write `-> nil`?

**Haru**: `-> nil` is a promise: "this returns `nil`, and always will".
`-> void` says "something comes back, but that may change. Do not depend on it".

**Sora**: Is it ever better not to promise?

**Haru**: Say you later end the method with `true`. With `nil`, you have to change the RBS too. With `void`, you don't.

::: big
Do not
depend on it
:::

## 3. Only for an if

**Haru**: The last one is `boolish`. You can see it in the `select` of an array.

```rbs
def select: () { (E element) -> boolish } -> Array[E]
```

**Haru**: `E` is the type of what is in the array. The part in `{ }` is the type of the block you pass.

**Sora**: The block takes one element and returns a `boolish`.

**Haru**: So what does this give?

```ruby
[3, nil, 5].select { |n| n }
```

**Sora**: The `nil` goes away: `[3, 5]`. Hm, that block returns neither `true` nor `false`.

**Haru**: For Ruby's `if`, everything but `nil` and `false` counts as yes. `select` works the same way.
So `boolish` says "I only use it in an `if`, so return what you like".

**Haru**: `bool` is only `true` and `false`. If `select` asked for a `bool`, Steep would warn about `{ |n| n }`.

## 4. One is different

**Sora**: `top`, `void`, `boolish`. In the end, don't they all mean "anything"?

**Haru**: Yes. As types, all three are the same: the very top. The RBS docs say so, and `boolish` is even defined that way.

```rbs
type boolish = top
```

**Haru**: What differs is what they tell the reader. `void` says "do not use it", and `boolish` says "only for an `if`".

**Sora**: Then `untyped` is the different one.

**Haru**: Yes. It can act as the top and as the bottom. As the top, it takes any value. As the bottom, it fits into any box. So nothing you do with it is an error.

| You write | It says |
| --- | --- |
| `top` | Look before you use it |
| `void` | Do not use it |
| `boolish` | Only for an `if` |
| `untyped` | Not known, not checked |

**Sora**: What if sigfactory wrote `top` in place of every `untyped`? Would that be safer?

**Haru**: Often the type is unknown and the code is right. With `top`, each correct method call there would become an error.
So where sigfactory does not know, it writes `untyped`.

::: summary What Sora learned
- `untyped` says "not checked". `top` says "look before you use it".
- Write `void` when nobody should use the return value. `nil` is a promise.
- Write `boolish` for a value that you only use in an `if`.
- As types, `top`, `void`, and `boolish` are the same. They tell the reader different things.
:::

**Sora**: Is there something between "anything" and "only a `Customer`"?

**Haru**: There is. That is [the next chat](interfaces.md).
