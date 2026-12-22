---
title: "Try it · Chat 3: Fewer unknowns"
---

::: summary In this chat
sigfactory cannot check the new class that Sora wrote. Sora writes RBS in one place, and then it can.
:::

## 1. It cannot check this?

**Sora**: I wrote a class that makes a label for a gift.

::: pin
```ruby
class GiftLabel
  def initialize(order)
    @order = order
  end

  def to_s = "For #{@order.customer.name}"
  def note = @order.nots
end
```
:::

**Sora**: I ran `check`, and it said this.

```
[warning] Steep cannot check the call
to `nots`: its receiver is untyped
```

**Haru**: It does not know what is in `@order`. So it does not know if `@order.nots` is right.

**Sora**: But the name is `order`. It is an `Order`.

**Haru**: A person reads it that way. But a name is not a promise.
Somebody could pass only the number of the order.

**Haru**: This "I do not know" is called **`untyped`**. It does not say that your code is wrong. It says that nobody checked it.

::: big
It says so
when it did not check
:::

## 2. Tell it one thing

**Sora**: How do I tell it?

**Haru**: Write a short RBS file under `sig/`.

```rbs
# sig/gift_label.rbs
class GiftLabel
  @order: Order

  def initialize: (Order order) -> void
  def to_s: () -> String
  def note: () -> String?
end
```

**Sora**: "`@order` is an `Order`." I can read that.

**Sora**: What happens when sigfactory writes the RBS again? Does it overwrite my file?

**Haru**: No. sigfactory writes only inside `sig/sigfactory/`.
It reads the files in the rest of `sig/`, and never changes them.

**Haru**: So keep your own RBS outside `sig/sigfactory/`. If you put a file there by mistake, sigfactory does not delete it. It stops and asks you to move it.

**Haru**: Now run `check` again.

```
6:36: [error] Type `(::Customer | nil)`
  does not have method `name`
7:20: [error] Type `::Order`
  does not have method `nots`
```

**Sora**: Two mistakes! `nots` is a typo. I wanted `note`.

**Sora**: And the other one says that the customer can be `nil`?

**Haru**: The customer may be deleted while the order stays. The database of this app has no rule against that, no foreign key.

**Sora**: I wrote `@order.customer&.name`, and I fixed `note`.

```
0 diagnostics (63 in the baseline)
```

**Haru**: +🎉

**Sora**: I only told it about the order, and it checked the customer too.

**Haru**: sigfactory already wrote everything about `Order`.
Once it knows one thing, it can check what comes after it.

::: unpin
:::

## 3. Where to start

**Haru**: When you are not sure, ask sigfactory.

| What you want to know | Command |
| --- | --- |
| What is unknown, and why | `sigfactory untyped` |
| Calls such as `where` that it could not check | `sigfactory unchecked` |
| How much has a type | `sigfactory stats` |

**Haru**: For example, `unchecked` says this.

```
where is not checked: @customer.orders
is untyped; Restock declares no type
for @customer; Coupon, Customer, and
GiftCoupon answer orders
```

**Sora**: It even gives a hint: these three have `orders`.

**Haru**: But it does not choose one for you. That is your decision.

**Sora**: Do I have to write this for every class?

**Haru**: That is not the plan. The goal is that a person writes almost nothing.

**Haru**: sigfactory can also work out types from the code itself. That part is still off at first.
We will talk about it in [chat 6](06-your-own-code.md).

::: summary What Sora learned
- `untyped` means "I do not know". sigfactory tells you which places it did not check.
- A short RBS file under `sig/` lets it check what comes after.
- When you are not sure, look at `sigfactory untyped` and `sigfactory unchecked`.
:::

**Sora**: I can use it now! But how does it know everything about `Order`?

**Haru**: From here on, we look inside. Go to [the next chat](04-the-running-app.md).
