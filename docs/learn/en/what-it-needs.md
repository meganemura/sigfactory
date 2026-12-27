---
title: "How it works · Chat 9: What an argument needs"
---

::: summary In this chat
Calls can tell us the type of an argument. When its class is unknown, the body can still tell us which methods it needs.
:::

## 1. Collect the calls

**Sora**: I want to put a name on each thank-you note. I set `Sigfactory.infer_types = true` in `config/sigfactory.rb` so sigfactory can infer types for methods I write.

::: pin
```ruby
class ThankYouNote
  def greeting(person)
    "Dear #{person.name},"
  end
end
```
:::

**Sora**: I call it in just one place. I look up one customer using our `Customer` model and pass that customer in.

**Haru**: Save the class in `app/services/thank_you_note.rb`. Put the calls in the `run` method below. Leave out file name comments to match the line numbers.

```ruby
# app/services/note_desk.rb
class NoteDesk
  def run
    ThankYouNote.new.greeting(Customer.find(1))
  end
end
```

**Haru**: In this Shop example, sigfactory can follow the call. Here is the generated type, with the optional block left out.

```rbs
def greeting: (::Customer person) -> ::String
```

**Sora**: Why are there two names in `::Customer person`?

**Haru**: The type comes first, then the parameter name. Inside `greeting`, `person` is the customer we found with `Customer.find(1)`.

**Sora**: What if I pass the order itself by mistake?

```ruby
order = Order.find(1)
ThankYouNote.new.greeting(order)
```

**Haru**: Replace the original call with those lines. Here and below I pulled one finding out of `sigfactory check` and broke it into lines.

```
app/services/thank_you_note.rb:3:19: [error]
Type `::Order` does not have method `name`
```

**Sora**: The error is inside the method!

**Haru**: Yes. This time the call tells us `person` is an `Order`. The body shows what goes wrong.

::: unpin
:::

## 2. Two calls

**Sora**: So `order` is the order and `order.customer` is the customer who placed it. What if I call `greeting` once with each?

```ruby
order = Order.find(1)
ThankYouNote.new.greeting(order.customer)
ThankYouNote.new.greeting(order)
```

```
app/services/thank_you_note.rb:3:19: [error]
Type `(::Customer | ::Order | nil)`
does not have method `name`
```

**Haru**: The two calls give us a choice of types. Even the customer could be missing. Decide what the shop should do then, before calling the method.

**Sora**: What if I want the call itself checked?

**Haru**: If the shop requires a customer, write that promise in `sig/thank_you_note.rbs`.

```rbs
class ThankYouNote
  def greeting: (Customer person) -> String
end
```

**Sora**: Now the error points to the call. Even the line that passes the customer needs a check for `nil`.

```
app/services/note_desk.rb:4:30: [error]
Cannot pass a value of type
`(::Customer | nil)` as an argument
of type `::Customer`
```

## 3. When the class is unknown

**Sora**: What if we cannot find all the calls?

**Haru**: Sometimes the body still tells us what the value needs. Here it always calls `name`. We can express that as an **interface**, a type that asks for methods.

```rbs
interface _Needs_name
  def name: (?) -> untyped
end
```

**Haru**: This is a simplified example. `(?)` leaves the arguments open. We do not know the return type either. See [interfaces in RBS Basics](interfaces.md) for how to use one.

**Sora**: And if it only calls `name` for a long greeting?

**Haru**: If a flag decides that, sigfactory can sometimes write separate signatures for the two cases. These are called overloads. One can take any value (`top`), while the other asks for `name`.

## 4. Known from where it goes

**Sora**: Some methods only pass the value on. This one does not even call `name`.

::: pin
```ruby
class Basket
  def place(customer)
    Order.create!(customer: customer)
  end
end
```
:::

**Sora**: Is `customer` the same as `person` from the greeting?

**Haru**: You can pass the same customer to both methods. The parameter is named `person` in `greeting` and `customer` in `place`.

**Sora**: Then why does `customer: customer` say it twice?

**Haru**: On the right is the customer you passed to `place`. On the left, `customer:` tells Rails who placed the order. The `Order` model says `belongs_to :customer`.
What if you put something else there, such as a `Coupon`?

**Sora**: Rails raises an error.

**Haru**: So sigfactory can write the class, even if nobody calls `place` yet.

```rbs
def place:
    (::Customer? customer) -> …
```

**Sora**: Not an `interface` this time. A `Customer` or `nil`! Here is the finding when I pass a `Coupon`.

```
app/services/till.rb:3:21: [error]
Cannot pass `Coupon` as `customer`:
`Basket#place` needs a value
of class `Customer`
```

**Haru**: There is one more rule that looks at where the value goes.
Even before anyone calls the method, sigfactory can give `name` the type `String` if all the method does with it is pass it to `Customer.create!(name: name)`.

::: unpin
:::

**Haru**: Why may sigfactory say so? [A contract](prove-a-contract.md) and [passing arguments](pass-it-on.md) explain the proofs about the models.

::: summary What Sora learned
- A call can tell us the class. An error can then appear inside the method.
- An interface tells us which methods a value needs. A type can also come from where a method passes the value.
- These rules need `infer_types`, off by default.
:::

**Sora**: How do you know that the rule for "always" has no hole?

**Haru**: Today, tests check it. But however many examples you collect, they are only what you tried. They do not show that no hole is left.

**Haru**: To speak about every case, you need another tool. [The next chat](test-and-proof.md) starts with proofs, from zero.
