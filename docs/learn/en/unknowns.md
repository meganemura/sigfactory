---
title: "Try it · Chat 5: Fewer unknowns"
---

::: summary In this chat
sigfactory says that it cannot check the new class that Sora wrote. Sora writes one short RBS file, and then it can.
:::

## 1. It cannot check this?

**Sora**: This is the class. It makes a label for a gift.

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

**Sora**: Here is one warning from `check`. I left out the location and wrapped the line.

```
[warning] Steep cannot check the call
to `nots`: its receiver is untyped
```

**Haru**: You get the same notice for `customer` and `name`. Let's look at this one.

**Haru**: The receiver is the object that you call `nots` on. Here it is `@order`.
sigfactory does not know what is in `@order`, so it does not know if `@order.nots` is right.

**Sora**: But the name is `order`. It is an `Order`.

**Haru**: A person reads it that way. But a name is not a promise.
Somebody could pass only the number of the order.

**Haru**: This is the **`untyped`** from [chat 3 (reading RBS)](reading-rbs.md). sigfactory does not say that your code is wrong. It says that it did not check here.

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

**Sora**: "`@order` is an `Order`." I can read that now!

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

**Haru**: I left out the file name. `6:36` is line 6, column 36.

**Sora**: Two mistakes! `nots` is a typo. I wanted `note`.

**Sora**: And the other one says that the customer may be `nil`?

**Haru**: The customer may be deleted while the order stays. The database of this app has no rule against that, no foreign key.

**Haru**: `customer_id` is already `null: false`. If you add a foreign key, the database keeps the customer in place. Then the type is no longer "or `nil`", and this finding goes away.

**Sora**: This time I wrote `@order.customer&.name`, and I fixed `note`.

```
0 diagnostics (31 in the baseline)
```

**Haru**: :ok:

**Sora**: I only told it about the order, and it checked the customer too.

**Haru**: sigfactory already wrote everything about `Order`.
Once it knows one thing, it can check what comes after it.

**Sora**: What if the RBS that I wrote is wrong?

**Haru**: Where it can check, it tells you that the code and the RBS do not fit, as in [chat 2 (type basics)](what-is-a-type.md).
It also tells you when your RBS does not fit the running app, for example when you wrote a method that does not exist.

**Sora**: What if sigfactory writes the same method?

**Haru**: sigfactory skips a method that you already wrote. The two never collide.

::: unpin
:::

## 3. Where to start

**Haru**: When you are not sure, ask sigfactory.

| What you want to know | Command |
| --- | --- |
| What is unknown, and why | `sigfactory untyped` |
| Where one line may help most (a rough guide) | `sigfactory untyped --lines` |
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

**Haru**: sigfactory can also find types in the code itself. That part is still off by default.
We will talk about it in [chat 8 (type inference)](your-own-code.md).

::: summary What Sora learned
- `untyped` means "I do not know". sigfactory tells you which places it did not check.
- A short RBS file under `sig/` lets it check what comes after.
- When you do not know where to write one, look at `sigfactory untyped --lines`.
:::

**Sora**: I can use it now! But how does it know everything about `Order`?

**Haru**: From here on, we look inside. Go to [the next chat](the-running-app.md).
