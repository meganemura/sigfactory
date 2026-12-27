---
title: "RBS Basics 4: What is bot short for?"
---

::: summary In this chat
Compare `top`, which accepts everything, with `bot`, which accepts nothing. Use the difference to find a missing branch.
:::

## 1. Not a robot

**Mina**: I looked at the RBS of Ruby's own `exit`, and found a type I don't know.

```rbs
def exit: (?int | bool status) -> bot
```

**Mina**: It returns a `bot`. A robot?

**Mina**: :question:

**Haru**: Sorry, no robots. It is short for **bottom**.

**Mina**: The bottom of what?

**Haru**: Some types are wide and some are narrow. Put the wide ones above the narrow ones, and `bot` is at the very bottom.

**Haru**: The real line has the mark `self?.` after `def`. It is left out here. `int` means "something Ruby can use as an integer".

## 2. Wide and narrow

**Haru**: Think of a type as a box for values. What goes into the `String` box?

**Mina**: Strings.

**Haru**: And into the `String | Integer` box?

**Mina**: Strings and integers. It takes more values than the `String` box.

**Haru**: That is what "wide" means. Make the box wider and wider, and in the end it takes anything. That is `top`.
Now make it narrower and narrower.

**Mina**: A box that takes nothing?

**Haru**: Correct. That is `bot`.

```mermaid
flowchart TD
  T["top: takes anything"] --> U["String | Integer"]
  U --> S["String"]
  U --> I["Integer"]
  S --> B["bot: takes nothing"]
  I --> B
```

## 3. A method that never comes back

**Mina**: What is a box good for when nothing goes in?

**Haru**: What happens to your program when you call `exit`?

**Mina**: It ends there. Oh! Nobody is left to take the return value.

**Haru**: Right. When no value fits the box of the return value, the method never comes back.

**Mina**: Is that different from returning `nil`?

**Haru**: Yes. With `nil`, the method comes back with the value `nil`, and the next line runs. With `bot`, the next line does not run.

**Haru**: A method that always raises is the same.

::: pin
```ruby
# lib/label.rb
class Label
  def fail!(message)
    raise ArgumentError, message
  end

  def text(name)
    fail!("name is missing") if name.nil?
    name.upcase
  end
end
```
:::

**Haru**: `text` takes a `String?`. If the RBS says that `fail!` returns `void`, Steep reports this.

```
lib/label.rb:9:9: [error]
Type `(::String | nil)` does not have
method `upcase`
```

**Mina**: "`name` may be `nil`." But `fail!` on the line above stops that.

**Haru**: You can see that. But where `fail!` is called, Steep reads only its RBS, not its body.
`void` says "do not use the value". It does not say that the method never comes back.

**Haru**: So write `bot`.

```rbs
def fail!: (String message) -> bot
```

**Mina**: The error is gone!

**Haru**: Now Steep knows that `fail!` never comes back. If Ruby gets to the `upcase` line, `name` is not `nil`.

**Mina**: What if I lie, and write `bot` for a method that does come back?

**Haru**: Steep compares the type with the body. Change the `raise` line to `puts message`, and you get this.

```
lib/label.rb:3:6: [error]
Cannot allow method body have type `nil`
because declared as type `bot`
```

::: unpin
:::

## 4. The value that a case forgot

**Haru**: You can write `bot` for an argument too. Let's make a method of our own, and call it `never`.

```rbs
def never: (bot value) -> bot
```

**Mina**: It takes its argument in a box that takes nothing... so I can't pass anything?

**Haru**: That is the point. It says "no value ever gets here".
Let’s display the status of an order at the festival stall.

::: pin
```ruby
# lib/order_label.rb
class OrderLabel
  def text(order)
    status = order.status
    case status
    when "pending" then "Waiting for payment"
    when "paid" then "Packing"
    when nil then "Draft"
    else never(status)
    end
  end

  def never(value)
    raise "unknown value: #{value}"
  end
end
```
:::

**Haru**: Describe an order in `sig/order.rbs`. A quoted string in a type stands for just that string.

```rbs
class Order
  def status: () -> ("pending" | "paid" | "shipped")?
end
```

**Haru**: In your own `sig/`, write this.

```rbs
class OrderLabel
  def text: (Order order) -> String
  def never: (bot value) -> bot
end
```

**Haru**: Run `steep check` with [our Steep setup](rbs-check.md). Here’s part of the finding, wrapped.

```
lib/order_label.rb:9:15: [error]
Cannot pass a value of type `"shipped"`
as an argument of type `bot`
```

**Mina**: I forgot `"shipped"`!

**Haru**: Steep reads the `case` from the top. It starts with every value that the variable `status` can hold, and takes away the ones you wrote after `when`.
When all of them are gone, no value is left for `else`. That is `bot`, so you can pass it to `never`.

**Mina**: And while `"shipped"` is left, it is not `bot`, so I can't.

**Mina**: I added `when "shipped"`, and the error is gone.

**Haru**: Now add `| "canceled"` after `"shipped"` in the signature. Which value remains?

**Mina**: So when I add a value, it tells me which `case` to fix!

**Haru**: +👍

**Haru**: One limit. If the argument `order` is `untyped`, `status` is `untyped` too, and Steep finds nothing here. Then `never` can only raise when the app runs.

::: unpin
:::

::: summary What Mina learned
- Types are wide or narrow. `top` takes anything, and `bot` takes nothing.
- A method that returns `bot` never comes back.
- An argument of type `bot` says "no value gets here". It finds the value that a `case` forgot.
:::

**Mina**: `top` takes anything. Is it the same as `untyped`?

**Haru**: They look alike, but they are quite different. See [the next chat](anything.md).
