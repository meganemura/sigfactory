---
title: "Try it · Chat 1: A typo that nobody notices"
---

::: summary In this chat
A typo in `where` fails late. Sora writes code that finds orders, and learns how to find the typo before the code runs.
:::

## 1. No error

**Sora**: I wrote code that finds the paid orders.

```ruby
orders = Order.where(staus: "paid")
```

**Haru**: You wrote `staus`. It should be `status`.

**Sora**: 😮

**Sora**: But I ran this line, and there was no error.

**Haru**: `where` only writes down what to look for.
Rails asks the database later, when you use the result.

**Haru**: So the error comes later too.

```
SQLite3::SQLException: no such column: orders.staus
```

**Sora**: Then the first person to notice may be a user who opens the page.

**Haru**: Yes, unless a test runs that line.

::: big
Find it
before it runs
:::

## 2. Find it before it runs

**Haru**: This is what sigfactory says.

```
$ bundle exec sigfactory check
app/services/checkout.rb:17:37: [error]
Order has no column staus.
Did you mean status?
```

**Sora**: It even asks, "Did you mean `status`?"

**Haru**: The real message is one line, and it ends with a list of the columns of `Order`.

**Sora**: What else can it find?

**Haru**: I made some mistakes on purpose in a sample shop app. `sigfactory check` finds every one.

| The wrong code | What is wrong |
| --- | --- |
| `Order.includes(:custmer)` | `custmer` has no `o`. The association of an order is named `customer` |
| `Order.where(placed_at: 42)` | `placed_at` is a date and time, and `42` is a number |
| `Order.where(customer_id: Order.first!.id)` | It needs a customer's id, but this is an order's id |
| `Customer.first!.email.upcase` | A customer may have no `email` (`nil`), and then `upcase` fails |

**Sora**: The third one is great. Both ids are only numbers!

**Haru**: That code runs with no error, and then it shows you another customer's orders.

**Sora**: :wow:

## 3. Who finds the mistakes?

**Sora**: Does sigfactory read my code and look for mistakes?

**Haru**: Another tool does that part: a **type checker**. Its name is Steep.

**Haru**: Steep compares your code with a manual.
The manual says things like "`Order` has a `status`, and it is a string".

**Haru**: That manual is written in a language called **RBS**.

**Sora**: And who writes the manual?

**Haru**: That was the hard part. Columns, associations, classes, methods. A person had to write them all, and change them each time the app changed.

**Haru**: sigfactory makes the RBS from your app.

```mermaid
flowchart TB
  A["Your Rails app"] --> B["sigfactory makes the RBS"]
  B --> C["Steep compares"]
  A --> C
  C --> D["You read the mistake in the words of your model"]
```

**Sora**: Now I understand the name. It is a factory for signatures.

**Haru**: +👍

**Haru**: sigfactory also writes the message in the words of your model.
Steep's own words do not talk about columns.

::: summary What Sora learned
- A typo in `where` gives no error until you use the result.
- A type checker compares the code with a manual (RBS), and finds mistakes before the code runs.
- sigfactory makes that manual from your Rails app.
:::

**Sora**: I want to try it on my app.

**Haru**: Then let's install it in [the next chat](02-your-app.md).
