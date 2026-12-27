---
title: "RBS Basics 2: Catch one wrong call"
---

::: summary In this chat
Put Ruby and RBS in separate files. Read a finding from Steep and fix the call.
:::

**Mina**: Will RBS stop me if I give the ticket count as text?

**Haru**: Ruby still runs. We’ll use a type checker called Steep to compare the files before running the program.

**Haru**: To try it, start in an empty folder with Ruby and [Steep](https://github.com/soutaro/steep) available. Save this as `lib/ticket.rb`.

```ruby
class Ticket
  def price(count)
    count * 300
  end
end

Ticket.new.price("2")
```

**Mina**: Each ticket costs 300 yen. In `sig/ticket.rbs` I’ll say the method takes an integer and returns an integer.

```rbs
class Ticket
  def price: (Integer count) -> Integer
end
```

**Haru**: Tell Steep where to look. Put a file called `Steepfile` beside the `lib` and `sig` folders.

```ruby
target :app do
  signature 'sig'
  check 'lib'
end
```

**Mina**: I’ll predict which line it flags before I run it.

```sh
steep check
```

**Haru**: Here’s the first line of the finding, wrapped for reading.

```
lib/ticket.rb:7:17: [error]
Cannot pass a value of type `::String`
as an argument of type `::Integer`
```

**Mina**: Line 7, the `"2"`! Is `::String` just the string type?

**Haru**: Yes. The leading `::` looks up the name from the top level. Change the call to `price(2)` and check again.

**Mina**: It’s gone. But if I typed 30 instead of 300, it would still be an integer.

**Haru**: Exactly. Write a test for `Ticket.new.price(2) == 600` too.

::: summary What Mina learned
- Compare the call, signature and body. Check the arithmetic separately.
:::

**Haru**: Up next — [What if a name is missing?](rbs-shapes.md)
