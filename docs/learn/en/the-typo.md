---
title: "Start · Chat 1: What if there is no last order?"
---

::: summary In this chat
A coding agent wrote the code and Sora reviewed it. Why does opening a new customer’s page cause an error?
:::

## 1. What I missed in review

**Sora**: I asked a coding agent to show the total of a customer’s last order in the Shop app. It gave me these two lines.

```ruby
customer = Customer.first!
customer.last_order.total
```

**Sora**: I reviewed it. Fetch the first customer with `first!`, get their last order and read its total. It even worked when I tried it with a regular customer.

**Sora**: Then I tried a fresh database where the first customer had no orders. The page crashed.

**Haru**: Can I see the error?

```
NoMethodError: undefined method 'total' for nil
```

**Sora**: `nil` means there’s no value. But we do have a customer!

**Haru**: We’re missing the order. Look just to the left of `.total`. The value we call it on is the result of `customer.last_order`.

## 2. Catch it before it runs

**Sora**: When I reviewed the code, I only pictured someone with an order. Can I catch this before I open the page?

**Haru**: Let’s try `sigfactory check`. Here’s what I put in `app/services/receipt.rb`.

```ruby
class Receipt
  def amount
    customer = Customer.first!
    customer.last_order.total
  end
end
```

**Haru**: Here’s the finding for that call from `bundle exec sigfactory check`.

```
app/services/receipt.rb:4:24: [error]
Type `(::Order | nil)` does not have method `total`
```

**Sora**: It points at `total` on line 4. Does `Order | nil` mean an order or no order?

**Haru**: Yes. An order has a `total` method, but `nil` doesn’t. What should we show when there’s no order?

**Sora**: I want the screen to say “No orders yet”, so I’ll return `nil` for the amount.

```ruby
customer.last_order&.total
```

**Haru**: When the value on the left is `nil`, `&.` skips the call and returns `nil`. Otherwise we get the total as usual. The finding on that line is gone.

**Sora**: What if there are no customers?

**Haru**: Then `first!` raises before we get there. We handled the case of a missing order.

## 3. How can it tell?

**Haru**: Look in another file. The `Customer` model declares this association.

```ruby
has_one :last_order, -> { order(placed_at: :desc) }, class_name: "Order"
```

**Sora**: It puts the newest orders first and takes one.

**Haru**: Yes. Rails returns `nil` when a `has_one` association finds nothing. sigfactory boots the app, reads the association and writes down what kind of value the method returns. That kind is its type. RBS is the language we use to describe it.

```rbs
%a{pure} def last_order: () -> ::Order?
```

**Sora**: So the question mark after `::Order` means the order might be missing!

**Haru**: Exactly. A type checker called Steep compares that signature with the code. `sigfactory check` runs it before you run the part that displays the order.

**Sora**: Where else is it easy to lose track of the value?

| Call | Value before the last call | One option |
| --- | --- | --- |
| `customer.last_order.total` | An order or `nil` | Use `last_order&.total` to return `nil` for no order |
| `customer.email.upcase` | A string or `nil` | Use `email&.upcase` to return `nil` for no address |
| `Order.where(status: "paid").total` | A collection of orders | Use `first!` for the first order if an empty result should raise |

**Haru**: We tried all three in Shop. If the value we call a method on has type `untyped`, the checker skips the call.

## 4. The way ahead

**Sora**: I have heard of RBS and types, but that is all.

**Haru**: That is fine. We start from zero.

| Chats | What they are about |
| --- | --- |
| [Chat 2 (type basics)](what-is-a-type.md) [Chat 3 (reading RBS)](reading-rbs.md) | RBS from zero |
| [Chat 4 (setup)](your-app.md) [Chat 5 (reducing untyped)](unknowns.md) | Use it on your own app |
| [Chat 6 (the running app)](the-running-app.md) [Chat 7 (Rails methods)](rails-methods.md) [Chat 8 (type inference)](your-own-code.md) [Chat 9 (argument types)](what-it-needs.md) | How sigfactory works |
| [Chat 10 (tests and proofs)](test-and-proof.md) [Chat 11 (reading Lean theorems)](reading-lean.md) [Chat 12 (what is proved)](what-is-proved.md) | Lean from zero, and what sigfactory proves with it |
| [Chat 13 (current coverage)](how-far.md) [Chat 14 (future goals)](the-road.md) | How far it is today, and where it goes next |
| [Chat 15 (checking agent-written types)](a-promise.md) | How to check a type an agent writes |
| [RBS Basics](rbs-first.md) | Write your first signature |
| [Lean Basics](lean-first.md) | From calculations to proofs |
| [RBS × Lean](reuse-a-theorem.md) | Reuse a theorem about a festival badge |
| [sigfactory cases](prove-a-contract.md) | Prove a Rails contract |

**Haru**: If you know RBS, or want to try it now, you can jump to [chat 4 (setup)](your-app.md).
If you want to decide whether to use it, read [chat 13 (current coverage)](how-far.md) and [chat 14 (future goals)](the-road.md) after [chat 4 (setup)](your-app.md).

::: summary What Sora learned
- Check the value just before the call. An order has a `total` method.
- If the type allows `nil`, decide what should happen then.
- Calls on `untyped` values go unchecked.
:::

**Sora**: First I want to know what RBS is.

**Haru**: :nod:

**Haru**: Then let's start with the word "type" in [the next chat](what-is-a-type.md).
