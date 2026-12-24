---
title: "How it works · Chat 9: What an argument needs"
---

::: summary In this chat
The type of an argument comes from what the calls pass. When sigfactory cannot find every call, it can write what the value must have, and not what it is. That second part is still an experiment.
:::

## 1. Collect the calls

**Sora**: I wrote a class for thank-you notes, and I turned on `infer_types`, the switch from chat 8.

::: pin
```ruby
class ThankYouNote
  def greeting(person)
    "Dear #{person.name},"
  end
end
```
:::

**Sora**: There is only one call, and it passes a `Customer`.

```ruby
# app/services/note_desk.rb
ThankYouNote.new
  .greeting(Customer.find(1))
```

**Sora**: sigfactory wrote that it returns a `String`. But `person` is still `untyped`.

**Haru**: For an argument, sigfactory first collects the calls of the method.
If it can find every call in the app, it writes the type of what they pass.

**Sora**: Every call? There is one!

**Haru**: `sigfactory untyped` says why.

```
ThankYouNote parameter person of
method greeting: net-imap
lib/net/imap.rb:1005 may call
greeting, so sigfactory leaves its
parameters untyped
```

**Sora**: net-imap? That is a gem for mail. It does not know my class.

**Haru**: Probably not. But the name `greeting` is in the code of that gem too.
sigfactory writes no type on a "probably".

**Sora**: And with a name that nobody else uses?

**Haru**: Rename the method to `for_customer`, and you get this.

```rbs
def for_customer:
    (::Customer person) -> ::String
```

**Sora**: Now it is a `Customer`!

::: note
This is for a Rails app. If you write a gem, sigfactory cannot see the code of the people who use it, so the arguments of a `public` method stay `untyped`.
In an app there is one premise too: no gem puts the name of a method together from pieces and then calls it. `sigfactory assumed` prints it.
:::

## 2. We know what it needs

**Haru**: Back to `greeting`. We cannot be sure who calls it. So let's ask another question.

**Haru**: What does `greeting` do with `person`?

**Sora**: It calls `name`.

**Haru**: Always?

**Sora**: Always. There is no `if`.

**Haru**: So a value with no `name` always fails here. That much we can write as a type.

```rbs
interface _Needs_name
  def name: (?) -> untyped
end

class ::ThankYouNote
  def greeting: (_Needs_name person) -> ::String
end
```

**Haru**: sigfactory wrote this RBS, with one more switch on. We come to that switch at the end.
I left out the parts that do not matter here, such as the `::Sigfactory::` in front of `_Needs_name`.

**Haru**: An `interface` is a type for "anything that has these methods". It does not ask for a class.
`(?)` means "any arguments".

**Sora**: "Please pass something that has `name`."

**Haru**: :ok:

::: big
Say only
what it needs
:::

**Haru**: To write an `interface` by hand, see [extra 3 on RBS](interfaces.md).

## 3. What it finds

**Sora**: Oops. I changed it to write a note for an order, and I passed the order itself.

```ruby
# app/services/note_desk.rb,
# lines 3 and 4
order = Order.find(1)
ThankYouNote.new.greeting(order)
```

**Sora**: Then `check` said this.

```
app/services/note_desk.rb:4:30: [error]
Cannot pass `Order` as `person`:
`ThankYouNote#greeting` needs
a value that answers `name`
```

**Sora**: An `Order` has no `name`. I meant `order.customer`!

**Haru**: While `person` was `untyped`, nothing said that the order was wrong.

**Sora**: So now sigfactory knows that `person` is a `Customer`?

**Haru**: No. It knows only that `person` must have `name`. It does not even know what `name` returns.

**Haru**: So it cannot check what comes after. If you type `person.name.upcsae`, it cannot say that this is wrong.

**Sora**: A class tells us much more.

**Haru**: +👍

::: note
When the class is known, the error is in another place. Pass an `Order` to `for_customer`, and the error is on the line of `person.name`: an `::Order` has no `name`. It does not say yet which call passed the `Order`.
:::

## 4. When it may be nil

**Sora**: I added a line that passes the customer. I left the line with the order in, to see what happens.

```ruby
# app/services/note_desk.rb,
# lines 3 to 5
order = Order.find(1)
ThankYouNote.new.greeting(order.customer)
ThankYouNote.new.greeting(order)
```

**Sora**: Only the order on line 5 is an error. But now the RBS has a `?`.

```rbs
def greeting:
    (_Needs_name? person) -> ::String
```

**Haru**: Think back to chat 5. What can `order.customer` be?

**Sora**: It may be `nil`.

**Haru**: With `nil` it fails, and with a `Customer` it works. A call that may work cannot be called a mistake.
So sigfactory adds the `?` and lets `nil` through.

**Sora**: So the `?` does not mean that `nil` is fine here.

**Haru**: Right. If the customer of the order is gone, line 4 fails, and `check` says nothing about it. That is a weak point.

**Sora**: In chat 5, "may be `nil`" was enough for an error.

**Haru**: That error came from a type that you wrote: `Order`.
sigfactory added this `interface` by itself. So it may stop only calls that surely fail.

**Sora**: Can I write the type myself here too?

```rbs
# sig/thank_you_note.rbs
class ThankYouNote
  def greeting:
    (Customer person) -> String
end
```

**Haru**: Yes. Now it finds line 4 as well.

```
app/services/note_desk.rb:4:30: [error]
Cannot pass a value of type
`(::Customer | nil)` as an argument
of type `::Customer`
```

**Haru**: Or say in the code what happens with `nil`.

```ruby
def greeting(person)
  name = person&.name || "friend"
  "Dear #{name},"
end
```

**Sora**: Then `nil` does not fail any more.

**Haru**: :nod:

::: note
The `interface` can also go away and leave `untyped`, for example when some call passes a string such as `"Ann"`. Other gems can add methods to `String`, so sigfactory cannot be sure that the call fails.
:::

::: unpin
:::

## 5. One for each way to call

**Sora**: Now it can write a short note too.

```ruby
def greeting(person, long)
  return "Hi," unless long
  "Dear #{person.name},"
end
```

**Haru**: Does it always call `name`?

**Sora**: Not if `long` is `false`. So we cannot say that `person` must have it.

**Haru**: Not in one line. But only `long` decides it.
So sigfactory writes one line for each way to call.

```rbs
def greeting:
    (top person,
     (false | nil) long) -> ::String
  | (_Needs_name person,
     top long) -> ::String
```

**Sora**: There are two, with a `|` between them.

**Haru**: One for each way to call. They are called **overloads**.
A call takes the first one that fits, from the top.

**Sora**: What is `top`?

**Haru**: The type for "you may pass any value" ([extra 1 on RBS](bot-and-top.md)).

**Sora**: Then the first says: "if `long` is `false` or `nil`, `person` can be anything."
The second says: "if not, it must have `name`."

::: note
Here, and in the RBS with the `?`, there is one more line with a `|`. It is there only to check the inside of the method, and a call without a block never fits it.
:::

**Haru**: Let us pass an order.

```ruby
# app/services/note_desk.rb
# lines 4 and 5
ThankYouNote.new.greeting(order, false)
ThankYouNote.new.greeting(order, true)
```

```
app/services/note_desk.rb:5:4: [error]
`ThankYouNote#greeting` takes
no such call: `person` has to be
a value that answers `name`
when `long` is true
```

**Sora**: Only the call with `true` is wrong. It can tell them apart!

::: big accent
Only calls that
always run
:::

**Haru**: This works only when an argument such as `long` decides it.
If the method skips `name` before six in the morning, the caller cannot see that. Then `person` stays `untyped`.

## 6. Known from where it goes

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

**Haru**: It goes to the `customer` of an `Order`, and the model says `belongs_to :customer`.
What if you put something else there, such as a `Coupon`?

**Sora**: Rails raises an error.

**Haru**: So sigfactory can write the class, even if nobody calls `place` yet.

```rbs
def place:
    (::Customer? customer) -> …
```

**Sora**: Not an `interface` this time. A `Customer`!

```
app/services/till.rb:3:21: [error]
Cannot pass `Coupon` as `customer`:
`Basket#place` needs a value
of class `Customer`
```

**Haru**: There is one more rule that looks at where the value goes.
If a method only passes `name` on to `Customer.create!(name: name)`, its `name` is a `String`, the same type that `create!` takes.

::: unpin
:::

::: note
Why may sigfactory say so? [Extra 1 on Lean](prove-a-contract.md) and [extra 4 on Lean](pass-it-on.md) prove it.
:::

## 7. Counted apart

**Sora**: Then many more arguments have a type now.

**Haru**: The ones with an `interface` are counted apart. `sigfactory stats` puts them on a line of their own. This is the line for the whole Shop app.

```
interface only: 8 calls on a value
known by the methods it needs,
not counted as typed
```

**Sora**: Together, the number would look too good.

**Haru**: Yes. "It is a `Customer`" says much more than "it must have `name`".

**Sora**: What if I do not call `name`, and write `"Dear #{person},"`?

**Haru**: To make a string, `to_s` is enough. So sigfactory writes this.

```rbs
def greeting:
    (_Needs_to_s person) -> ::String
```

**Sora**: Any normal object has `to_s`. Is that not the same as `untyped`?

**Haru**: You can pass almost the same things. But `untyped` means "we do not know". This means "we know that anything will do".
If the method only tests the argument in an `if`, sigfactory writes `top`.

**Haru**: "Anything will do" is not a type that we found, either. So `sigfactory rbs` counts these apart too. (I left out a part in the middle.)

```
gave 5 parameters an interface
of what the body needs, …
4 the type of the place it is
handed on to; 3 more take
any value
```

**Sora**: Five have an `interface`, four have the type of the place they go to, and three more can be anything.

**Haru**: The types from the calls need only `infer_types`.
The `interface`, and the rules that look at where the value goes, are still an experiment. We sometimes find code where it asks for too much, and fix that.

**Haru**: They are off by default. They run only with `infer_types` on, and with this in front of the command.

```
$ SIGFACTORY_INTERFACES=1 \
    bundle exec sigfactory check
```

**Haru**: Put it in front of `rbs` and `stats` too. A run without it takes every `interface` away again.

::: summary What Sora learned
- When sigfactory finds every call in the app, an argument gets the type of what the calls pass.
- When it does not, it can write what the value must have, as an RBS `interface`. It lists only the methods that are always called.
- When a method only passes a value on, the place it goes to can tell the type.
- When a `true` or `false` argument changes what is needed, it writes one line for each way to call.
- It stops only calls that surely fail. A value that may be `nil` gets through. To find those too, write the type yourself.
- An `interface` is counted apart from the types that name a class. It is still an experiment, and off by default.
:::

**Sora**: How do you know that the rule for "always" has no hole?

**Haru**: Today, tests check it. But however many examples you collect, they are only what you tried. They do not show that no hole is left.

**Haru**: To speak about every case, you need another tool. [The next chat](test-and-proof.md) starts with proofs, from zero.
