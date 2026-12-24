---
title: "More RBS · Extra 1: What is bot short for?"
---

::: summary In this chat
More RBS, for after chat 5. `top` is the type that holds anything, and `bot` is the type that holds nothing. The one that holds nothing can find a value that your `case` forgot.
:::

## 1. Not a robot

**Sora**: I looked at the RBS of Ruby's own `exit`, and found a type I don't know.

```rbs
def exit: (?int | bool status) -> bot
```

**Sora**: It returns a `bot`. A robot?

**Sora**: :question:

**Haru**: Sorry, no robots. It is short for **bottom**.

**Sora**: The bottom of what?

**Haru**: Some types are wide and some are narrow. Put the wide ones above the narrow ones, and `bot` is at the very bottom.

::: note
The real line has the mark `self?.` after `def`. It is left out here. `int` means "something Ruby can use as an integer".
:::

## 2. Wide and narrow

**Haru**: Think of a type as a box for values. What goes into the `String` box?

**Sora**: Strings.

**Haru**: And into the `String | Integer` box?

**Sora**: Strings and integers. It takes more values than the `String` box.

**Haru**: That is what "wide" means. Make the box wider and wider, and in the end it takes anything. That is `top`.
Now make it narrower and narrower.

**Sora**: A box that takes nothing?

**Haru**: Correct. That is `bot`.

```mermaid
flowchart TD
  T["top: takes anything"] --> U["String | Integer"]
  U --> S["String"]
  U --> I["Integer"]
  S --> B["bot: takes nothing"]
  I --> B
```

::: big
The box that
takes nothing
:::

## 3. A method that never comes back

**Sora**: What is a box good for when nothing goes in?

**Haru**: What happens to your program when you call `exit`?

**Sora**: It ends there. Oh! Nobody is left to take the return value.

**Haru**: Right. When no value fits the box of the return value, the method never comes back.

**Sora**: Is that different from returning `nil`?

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

**Sora**: "`name` may be `nil`." But `fail!` on the line above stops that.

**Haru**: You can see that. But where `fail!` is called, Steep reads only its RBS, not its body.
`void` says "do not use the value". It does not say that the method never comes back.

**Haru**: So write `bot`.

```rbs
def fail!: (String message) -> bot
```

**Sora**: The error is gone!

**Haru**: Now Steep knows that `fail!` never comes back. If Ruby gets to the `upcase` line, `name` is not `nil`.

**Sora**: What if I lie, and write `bot` for a method that does come back?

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

**Sora**: It takes its argument in a box that takes nothing... so I can't pass anything?

**Haru**: That is the point. It says "no value ever gets here".
Let's use it on an order of the Shop app.

::: pin
```ruby
# app/services/order_label.rb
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

**Haru**: The model declares the `status` column of an order with `enum`. sigfactory writes each string that it can hold into the RBS.

```rbs
def status: () -> ("pending" | "paid" | "shipped")?
```

**Haru**: In your own `sig/`, write this.

```rbs
class OrderLabel
  def text: (Order order) -> String
  def never: (bot value) -> bot
end
```

**Haru**: Now run `sigfactory check`.

```
app/services/order_label.rb:9:15: [error]
Cannot pass a value of type `"shipped"`
as an argument of type `bot`
```

**Sora**: I forgot `"shipped"`!

**Haru**: Steep reads the `case` from the top. It starts with every value that the variable `status` can hold, and takes away the ones you wrote after `when`.
When all of them are gone, no value is left for `else`. That is `bot`, so you can pass it to `never`.

**Sora**: And while `"shipped"` is left, it is not `bot`, so I can't.

::: big accent
What is left,
you forgot
:::

**Sora**: I added `when "shipped"`, and the error is gone.

**Haru**: The best part comes later. Add `"canceled"` to the `enum` and write the RBS again with `sigfactory rbs`. The same error comes back, now for `"canceled"`.

**Sora**: So when I add a value, it tells me which `case` to fix!

**Haru**: +👍

**Haru**: One limit. If the argument `order` is `untyped`, `status` is `untyped` too, and Steep finds nothing here. Then `never` can only raise when the app runs.

::: unpin
:::

::: note
The types in these extra chats are for the RBS you write yourself in `sig/`. In the types that sigfactory works out from your own code, there is no `bot` yet. For the `fail!` above, it writes `void`. It writes `top` for an argument that can be anything, but that is still an experiment ([chat 9](what-it-needs.md)).
:::

::: summary What Sora learned
- Types are wide or narrow. `top` takes anything, and `bot` takes nothing.
- A method that returns `bot` never comes back.
- An argument of type `bot` says "no value gets here". It finds the value that a `case` forgot.
:::

**Sora**: `top` takes anything. Is it the same as `untyped`?

**Haru**: They look alike, but they are quite different. See [the next chat](anything.md).
