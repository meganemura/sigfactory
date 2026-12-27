---
title: "Start · Chat 1: A typo that nobody notices"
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

**Haru**: So the error comes later too. Here is its first line.

```
SQLite3::SQLException: no such column: orders.staus:
```

**Sora**: Then the first person to notice may be a user who opens the page.

**Haru**: Yes, unless a test runs that line.

## 2. Find it before it runs

**Haru**: A tool called **sigfactory** says this.

```
$ bundle exec sigfactory check
app/services/checkout.rb:17:37: [error]
Order has no column staus.
Did you mean status?
```

**Sora**: It even asks, "Did you mean `status`?"

**Haru**: The real message is one line, and it ends with a list of the columns of `Order`.

**Sora**: What else can it find?

**Haru**: I made some mistakes on purpose in a sample shop app. It finds each one before the code runs.

| The wrong code | What is wrong |
| --- | --- |
| `Order.includes(:custmer)` | `custmer` has no `o`. The association of an order is named `customer` |
| `Order.where(placed_at: 42)` | `placed_at` is a date and time. The number `42` cannot match it |
| `Customer.first!.email.upcase` | A customer may have no `email` (`nil`), and then `upcase` fails |

**Sora**: The third one works on most days, and then fails one day.

**Haru**: +👍

**Sora**: Is it like RuboCop?

**Haru**: Not quite. RuboCop looks mostly at how the code is written. It does not know which columns `Order` has.

**Sora**: :wow:

## 3. How does it know?

**Sora**: It does not run the code. So how does it know?

**Haru**: Next to the code, there is a manual.

**Haru**: The manual says things like "`Order` has a `status`, and it is a string".
A tool compares the code with the manual, and looks for places that do not fit.

**Haru**: The manual is called **RBS**, and the tool that compares is called a **type checker**.

**Sora**: Who writes the manual?

**Haru**: Usually a person does. But a Rails app needs far too much of it.
So sigfactory makes it from your app.

```mermaid
flowchart TB
  A["Your Rails app"] --> B["sigfactory makes<br>the manual (RBS)"]
  B --> C["The type checker<br>compares"]
  A --> C
  C --> D["You read the mistake in the words of your model"]
```

**Sora**: What does the name mean?

**Haru**: What you write in RBS is called a **signature**, or `sig` for short. RBS files usually go in a folder called `sig/`. So sigfactory is a factory for signatures.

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
| [sigfactory cases](prove-a-contract.md) | Prove a Rails contract |

**Haru**: If you know RBS, or want to try it now, you can jump to [chat 4 (setup)](your-app.md).
If you want to decide whether to use it, read [chat 13 (current coverage)](how-far.md) and [chat 14 (future goals)](the-road.md) after [chat 4 (setup)](your-app.md).

::: summary What Sora learned
- A typo in `where` gives no error until you use the result.
- A type checker compares the code with a manual (RBS), and finds mistakes before the code runs.
- sigfactory makes that manual from your Rails app.
:::

**Sora**: First I want to know what RBS is.

**Haru**: :nod:

**Haru**: Then let's start with the word "type" in [the next chat](what-is-a-type.md).
