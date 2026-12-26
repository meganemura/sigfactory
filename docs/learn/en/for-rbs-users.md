---
title: "sigfactory for people who use RBS"
description: "For readers who know rbs, Steep, rbs_rails, or TypeProf: the ideas behind it, what it does today, and what it cannot do yet."
---

December 24, 2026

sigfactory boots a Rails app once and writes RBS for that app.
Steep then checks the app against it.
It stands on rbs, on Steep, and on what the RBS community has built.

This page explains the ideas behind sigfactory and how far it is today.
It does not rank tools.
A tool with another purpose is rightly built another way.

sigfactory is still in development.
"[What it cannot do yet](#s-what-it-cannot-do-yet)" lists its limits.

## What it does today

- **It writes RBS for the whole app.** That covers the columns, associations, and enums of the models, the route helpers, and every class and method the app defines.
  Where it does not know a type, it writes `untyped`.
- **An app with no RBS can start to use Steep.** `sigfactory init` writes a Steepfile and goes on to the first check.
- **It makes some of Steep's findings easier to read.** A misspelled column or association, or a value that does not fit a column, is said in the words of the model.
  The words of the other findings stay as Steep wrote them.
  Views are checked too, and so are tests if you turn that on.
- **It tells you where RBS written by hand disagrees with the running app.**
- **It helps you find the types that are missing.** `sigfactory untyped` lists the places with no type, each with its reason.
  With `--lines`, it lists the methods where one line of RBS may help, the easiest to answer first.
- **It finds types in the app's own code**, such as the result of a method. This is off by default.

## How it connects to other RBS tools

sigfactory writes ordinary RBS.
This is how it connects to the other tools.

| Tool | What it gives you | How sigfactory connects to it |
| --- | --- | --- |
| [rbs](https://github.com/ruby/rbs) | The language for types, and the types of Ruby's core and standard library | It is the ground sigfactory stands on. The types of Ruby itself come from rbs as they are |
| [Steep](https://github.com/soutaro/steep) | A check of the code against the declared types | Steep does the checking. sigfactory also asks Steep when it looks for types in the app's code |
| [gem_rbs_collection](https://github.com/ruby/gem_rbs_collection) | RBS for gems, cared for by the community | Where an app has it installed, sigfactory uses its declarations |
| [rbs_rails](https://github.com/pocke/rbs_rails) | RBS for models and path helpers, made from a booted Rails app | It has done this since 2020, long before sigfactory. Both read a booted app |
| [TypeProf](https://github.com/ruby/typeprof) | Types inferred for code that declares none, shown in the editor | Both infer types from code |
| [rbs-inline](https://github.com/soutaro/rbs-inline), and the inline declarations of rbs | A way to write your types right beside the code. What rbs-inline does is planned to move into rbs | This is where people write types. sigfactory has no such place |
| [rbs-trace](https://github.com/sinsoku/rbs-trace) | Types collected from the values that methods take and return while the code runs | The two look at different things. sigfactory reads the definitions of columns and methods |

sigfactory reads the RBS that people write in `sig/` too.
It does not write again what you declared there.
The same holds for the RBS that rbs_rails writes.
We put it in the sample Shop app, together with the RBS of gem_rbs_collection, and the number of findings stayed the same.

## Idea 1: write RBS for each app

RBS that everyone shares for a gem cannot name the columns of one app.
rbs_rails writes RBS for each app, with the methods for its columns and associations.
sigfactory follows the same idea.
Its RBS also lists the columns of the model for the arguments of `where` and similar methods.

```ruby
Order.where(staus: "paid")
# Order has no column staus. Did you mean status?
```

(The finding is shortened here.)

The price is size.
For the sample shop app, the file for `Order` alone is about 460 KB, and it is not made for people to read or edit.
rbs_rails [keeps to](https://github.com/pocke/rbs_rails/blob/master/DESIGN.md) the methods that Active Record generates, and its file for the same `Order` is about 17 KB.
If you want RBS of a size you can read, rbs_rails suits you better.

## Idea 2: build types from the bottom up

sigfactory settles types in order, starting with what is certain.
Each step uses only types that are already settled.

1. **The facts of the app.** The booted app gives its columns, associations, enums, routes, classes, and methods.
2. **Contracts.** For some methods of Rails and other gems, sigfactory holds what they return, and under which conditions.
   The next section explains them.
3. **The code of the app.** sigfactory writes the types it knows as RBS and asks the type checker again.
   It adds what is newly known, and repeats until nothing more is found.
   This step is off by default.
4. **People.** What no code says, such as the contents of JSON from outside, is for a person to write.

The third step goes like this:

```ruby
class GiftNote
  # String
  def title = "Gift note"
  # Integer, since title is a String
  def width = title.length
  # bool, since width is an Integer
  def wide? = width > 20
  # untyped
  def config = JSON.parse(File.read("gift.json"))
end
```

In TypeProf too, the type of one method leads to the type of the next.
It gave these four methods the same types.

If some code passes a `Customer` to `greeting(person)`, TypeProf tells you that `person` is a `Customer`.
That helps a lot when you want to understand the code.
sigfactory too takes the types of an app's parameters from the calls.
But it uses the types it writes to refuse calls that do not fit, so it writes one only when it can find every call.
Where a gem may call a method of the same name, or a call passes a value with no known type, it writes no class.
In the code of a gem it cannot see the calls of the people who use it, so it leaves the parameters of public methods `untyped`.
The price of this caution is that it tells you less.

## Idea 3: leave what is unknown untyped

A type that sigfactory could not confirm is not written. It stays `untyped`.
`sigfactory untyped` shows the reason.
As a result, many places still have no type.

For methods of gems, we are trying an approach called a contract.
A contract keeps a type together with the body that the method had when the type was checked.

| In a contract | Example |
| --- | --- |
| The premise | The body of `ActiveRecord::Core#present?` only returns `true` |
| The type | `def present?: () -> true` |

If the gem in your app has the method with the same body as in the contract, sigfactory writes the type.
If not, it goes back to `untyped`.

To make one contract, someone reads the gem's code and runs it to confirm the type.
That takes work, so today the contracts cover only a very small part of the public API of Rails and a few other gems.
gem_rbs_collection covers far more, with RBS that many people have written and reviewed.
Contracts do not replace it.

## Only some of the rules are proved in Lean

sigfactory calls itself "Verified RBS Generation".
That does not mean that all of it is proved.
The proofs are mostly about the rules that handle the types of contracts.

For example, when the premise of a type falls, sigfactory also withdraws the types that relied on it.
Types can rely on each other in a circle.
Trying examples did not feel like enough, so we proved in Lean 4 that this rule withdraws neither too little nor too much.

| What we want to be sure of | How |
| --- | --- |
| The type of a contract is right for the model of it written in Lean | Proof |
| When types are withdrawn, neither too few nor too many go | Proof |
| The check that a contract's type reached the RBS unchanged misses no difference | Proof |
| The model matches the real Rails | We run Rails and compare |
| The facts of the app were read correctly | Tests |
| The types found in the app's code are right | Mostly tests. The proofs have just begun |
| The RBS parser and the type checker work | We trust them |

What is proved is the rules.
Tests check that the Ruby program follows them.
Lean runs only while sigfactory is developed, and it does not check the RBS of your app.
[What the proofs cover](https://github.com/meganemura/sigfactory/blob/main/docs/verified-rbs-generation.md) draws the exact line.

## What it cannot do yet

- **Some findings are false.** In one of the three public apps we measure, false findings outnumber the true ones.
  This was measured with types from the app's code on, and with views, tests, and migrations checked too. [Chat 13](how-far.md) has the numbers.
- **Finding types in the app's code is off by default.** With it on, sigfactory still reports some correct code as wrong.
- **Many parameters have no type yet.** A parameter stays `untyped` when sigfactory cannot find every call, and the body does not show which methods it needs.
- **Outside Rails, few types are found yet.** sigfactory runs on gems and other plain Ruby projects, but what it can do there is limited.
- **It has to boot the Rails app to write the RBS.** A tool that needs no boot is easier to start with.
- **It supports Steep 2.2 only.** Other minor versions of Steep are not supported.
  Ruby 4.0 or later is required.
- **It is before 1.0.** Settings and output can change.
  We checked this page with the version on GitHub that is still in development. The released 0.3.0 does not have all of it yet, such as the check of views and `untyped --lines`.

## Where it is going

This section is about goals, not about what works today.

The goal is a type in every place, and a short list of what those types take on trust.
sigfactory's part is to **write what the code tells us, as narrowly as the code tells it**.
A coding agent writes the rest as promises, and the two are always shown apart.
Ruby code often knows what a value must be able to do before it knows the class of the value.
RBS has `interface` for saying that.
So we think of types in three levels.

| Level | What is written | What it says |
| --- | --- | --- |
| 1 | A class, a union of classes, or a literal | Which values can come |
| 2 | An `interface` | Which methods the value must have |
| 3 | `untyped`, with its reason | Nothing is known yet |

For example, if a method runs `person.name` however it is called, level 2 can be written:

```rbs
interface _Needs_name
  def name: (?) -> untyped
end

class ThankYouNote
  def greeting: (_Needs_name person) -> String
end
```

Where a `true` or `false` argument changes which methods are needed, sigfactory writes overloads.
This is part of finding types in the app's code ([chat 9](what-it-needs.md)), so it is off by default.
On four public apps, 451 of 1,430 parameters got an `interface`.
356 got a class or the like, and the rest are `untyped`.
These 356 include the ones shown to take any value (`top`).

We want to ask people only for types that someone who knows the app can write without a doubt.
The class of a value that comes from outside is one example.

To see whether the types are enough, we rename methods.
The goal is to rename 90% of the names that an app is free to change, safely, with these types alone.
Today it is 62% to 75% on three public apps.
This too was measured with types from the app's code on, and with views, tests, and migrations checked too.
Some of these names still leave something for a person to check.
The other goal is to have no false findings.

## Choose by what you want to do

Many of these tools work together, so take this as a guide from the task to the tool.

| What you want | What suits it |
| --- | --- |
| See types in the editor while you write | TypeProf |
| Have RBS for models and path helpers in a size you can read | rbs_rails with gem_rbs_collection |
| Keep the types you have in mind with the code | RBS written by hand, or inline declarations |
| Use RBS for gems, and help it grow | gem_rbs_collection |
| Make type declarations from running code | rbs-trace |
| Get RBS for a whole Rails app that has none, and look for mistakes with it | sigfactory with Steep |

When you try sigfactory, the RBS in your `sig/` stays as it is.
sigfactory writes RBS only inside `sig/sigfactory/`.

## Versions and sources

We checked the other tools on December 23, 2026, in the versions below.
If something about another tool is wrong or missing, please tell us in [an issue](https://github.com/meganemura/sigfactory/issues).

| Tool | Version | What we read |
| --- | --- | --- |
| rbs | 4.4.0 | [README](https://github.com/ruby/rbs), [inline declarations](https://github.com/ruby/rbs/blob/master/docs/inline.md) |
| Steep | Ran 2.1.0, and read about 2.2.0 | [README](https://github.com/soutaro/steep), [CHANGELOG](https://github.com/soutaro/steep/blob/master/CHANGELOG.md) |
| gem_rbs_collection | Ran revision 0a68f5d5 | [README](https://github.com/ruby/gem_rbs_collection), [CONTRIBUTING](https://github.com/ruby/gem_rbs_collection/blob/main/docs/CONTRIBUTING.md) |
| rbs_rails | Ran 0.13.1 | [README](https://github.com/pocke/rbs_rails), [DESIGN](https://github.com/pocke/rbs_rails/blob/master/DESIGN.md), and its source |
| TypeProf | Ran 0.33.2 | [README](https://github.com/ruby/typeprof) |
| rbs-inline | 0.14.0 | [README](https://github.com/soutaro/rbs-inline) |
| rbs-trace | 0.7.0 | [README](https://github.com/sinsoku/rbs-trace) |

The numbers of sigfactory were measured at these commits.
The size of the file for `Order` is from [commit 5267e3a](https://github.com/meganemura/sigfactory/blob/5267e3a5f7f96bc716a69c25c6d7a6a9099c58cc/test/fixture/shop/sig/sigfactory/order.rbs).
Renames and findings are from [commit 3a77dd4](https://github.com/meganemura/sigfactory/commit/3a77dd4da542f0a16a6f36ee28d4aa3affde90a3), and `interface` is from [commit 73dae12](https://github.com/meganemura/sigfactory/commit/73dae1239ea3cb97e81527778fc0368e475605c7).
By app, the parameters with an `interface` are 48 of 191 in CodeTriage, 77 of 271 in Writebook, 195 of 482 in Lobsters, and 131 of 486 in Campfire.
