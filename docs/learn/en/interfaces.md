---
title: "More RBS · Extra 3: A type without a class"
---

::: summary In this chat
Not "pass a `Customer`", but "pass something that has a `name`". That is what an RBS `interface` says.
:::

## 1. Thanks to both

**Sora**: I wrote a class that thanks people. I want it for customers, and for the suppliers of our mugs too.

::: pin
```ruby
# lib/thanks.rb
class Thanks
  def to(person)
    "Thank you, #{person.name}!"
  end
end

thanks = Thanks.new
thanks.to(Customer.new)
thanks.to(Supplier.new)
```
:::

**Sora**: In the RBS I wrote `def to: (Customer person) -> String`. Now the supplier is an error.

```
lib/thanks.rb:10:10: [error]
Cannot pass a value of type `::Supplier`
as an argument of type `::Customer`
```

**Haru**: `Customer | Supplier` would fix it.

**Sora**: But next month I may want to thank the staff, and then I have to add that too. What about `untyped`?

**Haru**: Then everything passes, even an `Order`, which has no `name`.

**Sora**: I want something in between.

**Sora**: :think:

## 2. Write what it needs

**Haru**: What does `to` do with `person`?

**Sora**: It calls `name`. That's all.

**Haru**: Then make a type of just that.

```rbs
interface _Named
  def name: () -> String
end

class Thanks
  def to: (_Named person) -> String
end
```

**Haru**: An `interface` is the type of "anything that has these methods". Its name always starts with `_`.

**Sora**: "Pass me something that has a `name`, which returns a string." Now both the customer and the supplier pass!

**Sora**: Don't I have to write "this is a `_Named`" in `Customer`?

**Haru**: No. If the RBS of `Customer` has a `name` that returns a string, that is enough.

::: big
What does
it have?
:::

**Sora**: It's like duck typing in Ruby.

**Haru**: It is the same idea. If it quacks like a duck, treat it as a duck. Nobody asks for its class.
An `interface` writes that "quacks" down as a type.

## 3. Both sides are checked

**Haru**: Pass an order. `Order` has no `name`.

```
Cannot pass a value of type `::Order`
as an argument of type `::_Named`
```

**Sora**: It stops me.

**Haru**: Now a guest. `Guest` has a `name`, but its RBS says `() -> String?`.

```
Cannot pass a value of type `::Guest`
as an argument of type `::_Named`
  ::Guest <: ::_Named
    () -> (::String | nil) <: () -> ::String
      (::String | nil) <: ::String
        nil <: ::String
```

**Haru**: Read `<:` as "the left one fits where the right one is asked for". Every line here is one that did not hold.

**Sora**: The last line says "`nil` does not fit where a `String` is asked for".
Oh, a guest with no name would get "Thank you, !".

**Haru**: So it checks what the method returns, not only that the method is there.

**Haru**: It checks the inside of the method too. What if `to` calls `person.email`?

```
Type `::_Named` does not have
method `email`
```

**Sora**: I wrote that I need only `name`, and then I used more.

**Haru**: +👍

::: unpin
:::

::: note
For the same reason, you cannot call `nil?` or `is_a?` on a `_Named`. Neither one is written in it.
:::

## 4. You use them every day

**Haru**: You already use an `interface` every day. This is the RBS of `puts`, again without the mark `self?.`.

```rbs
def puts: (*_ToS objects) -> nil

interface _ToS
  def to_s: () -> String
end
```

**Sora**: The `*` means "any number of them". So `puts` takes any number of things, and each one must have `to_s`.

**Haru**: You can read it. `puts` calls `to_s` to turn things into text, so its type says that it needs `to_s`.

**Sora**: Should I use an `interface` for every argument, then?

**Haru**: Not always. If you write `Customer`, you can use all of its other methods too.
For one class, write its name. For things of many classes, write an `interface`.

::: note
sigfactory can write an `interface` for an argument too. That part is still an experiment: see [chat 9](what-it-needs.md).
:::

::: summary What Sora learned
- An `interface` is the type of anything that has these methods. The class does not have to name the `interface`.
- Where you pass a value, it finds a missing method, and a method that returns the wrong type.
- Inside the method, it finds a call that the `interface` does not list.
:::

**Sora**: That was arguments. Can you write a return value without a class name too?

**Haru**: Yes, with `self`. See [the next chat](self.md).
