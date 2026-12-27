---
title: "RBS Basics 1: Write your first signature"
---

::: summary In this chat
Read a tiny Ruby method and describe how to use it in RBS.
:::

**Mina**: I’m Mina. I’m selling tickets for a festival. I know a little Ruby, but I’ve never written types.

**Haru**: I’m Haru. Let’s work it out together. Tickets are 300 yen each. What do two cost?

```ruby
class Ticket
  def price(count)
    count * 300
  end
end

Ticket.new.price(2)
```

**Mina**: 600 yen. But the form might send me `"2"`.

**Haru**: Good catch. What do you think `2 * 3` and `"2" * 3` give you?

**Mina**: With numbers I get `6`. With text it repeats the string and gives me `"222"`!

**Haru**: Right. A type describes a kind of value. Integers have type `Integer` and strings have type `String`. RBS is a language for describing the types Ruby methods accept and return.

```rbs
class Ticket
  def price: (Integer count) -> Integer
end
```

**Mina**: So `count` is the number of tickets. Is the total on the right of the arrow?

**Haru**: Yes. We call the input an argument and the result a return value. That line is a method signature. Keep the calculation in Ruby and put the types in a separate file.

**Mina**: Let me try one. What about `title`, a method that takes no arguments and returns the event name?

**Haru**: If the name is text, what goes after the arrow?

**Mina**: `def title: () -> String`. Now I can read empty parentheses too.

::: summary What Mina learned
- Write input types in parentheses and the result type after the arrow.
:::

**Haru**: Up next — [Catch one wrong call](rbs-check.md).
