---
title: "RBS · Chat 2: What is a type?"
---

::: summary In this chat
We leave Rails for a moment and think with a few lines of Ruby. What is a type? And why does writing it down help to find mistakes?
:::

## 1. 500500 yen

**Sora**: When I reviewed `last_order`, I assumed I’d get an order. Can we practice tracing values with something shorter?

**Haru**: Let’s work out the price of two matching mugs.

```ruby
# lib/register.rb
class Register
  def pair(yen)
    yen * 2
  end
end

register = Register.new
register.pair(500)    # => 1000
```

**Sora**: I tried a mug that costs 500 yen, and I got 1000. That is right.

**Haru**: Now a user types 500 into a form and sends it. Let's add a line for that.

```ruby
register.pair("500")  # => "500500"
```

**Sora**: 500500 yen!?

**Haru**: A value from a form is a string, even when it looks like a number.
In Ruby, `* 2` on a string repeats the string twice.

**Sora**: And there was no error.

**Haru**: `500` and `"500"` look alike, but they are different kinds of value.

## 2. The kind of a value

**Haru**: The kind of a value is called its **type**.

| Value | Type |
| --- | --- |
| `500` | `Integer` (a whole number) |
| `"500"` | `String` (text) |
| `true` and `false` | `bool` (yes or no) |
| `nil` | `nil` (nothing) |
| `Order.new` | `Order` |

**Sora**: So a class that I write is a type too.

**Haru**: The type tells you what you can do with a value.
You can call `upcase` on a string, and you cannot call it on a whole number.

## 3. Write the promise down

**Haru**: You meant `pair` to take a whole number. Does the code say that anywhere?

**Sora**: No. It was only in my head.

**Haru**: **RBS** is where you write it down. It is Ruby's official language for types.

```rbs
# sig/register.rbs
class Register
  def pair: (Integer yen) -> Integer
end
```

**Haru**: On the left of the arrow is what the method takes. On the right is what it returns.

**Sora**: "`pair` takes an integer and returns an integer."

**Haru**: +👍

**Sora**: Do I have to change my Ruby code?

**Haru**: No. RBS usually goes in a separate file.
Ruby does not look at it when your code runs. People and tools read it.

## 4. Compare the two

**Haru**: The type checker from [chat 1 (the missing order)](the-typo.md) compares the code with the RBS. We use one called **Steep**.

```
$ steep check
lib/register.rb:10:14: [error]
Cannot pass a value of type `::String`
as an argument of type `::Integer`
```

**Haru**: I broke the line to fit here, and left out the rest. The `::` only means "at the top level". You can ignore it.

**Sora**: Line 10 is `register.pair("500")`!

**Haru**: And we found it without running the code.

**Sora**: I changed it to `register.pair("500".to_i)`. Now Steep says nothing, and the answer is 1000.

**Haru**: +🎉

**Sora**: What if I make the mistake in the RBS?

**Haru**: Let's write a lie: "it returns a string".

```rbs
def pair: (Integer yen) -> String
```

```
lib/register.rb:3:6: [error]
Cannot allow method body have type
`::Integer` because declared as
type `::String`
```

**Sora**: The body gives an `Integer`, but the RBS says `String`.

**Haru**: Steep does not say which one is wrong.
It says that the code and the RBS do not fit. A person decides what to fix.

::: summary What Sora learned
- A type is the kind of a value. `500` and `"500"` have different types.
- RBS says what a method takes and what it returns, in a file apart from the Ruby code.
- A type checker finds places where the code and the RBS do not fit, without running the code.
:::

**Sora**: RBS is shorter than I expected. I want to see more of it.

**Haru**: Let's read some in [the next chat](reading-rbs.md).
