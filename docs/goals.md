# Goals

## The goal

**Together with a coding agent, give every place in a Rails application a type, and show what those types take on trust as a list short enough for a person to read.**

A place is a method's result, a parameter, or an instance variable of the application's own code.
The application includes its tests. In tests, measure the calls whose receiver class is known, including calls inside examples and setup blocks. A change to the application should identify the test lines it breaks before the suite runs.
Three things must be true, and they are the goal:

1. **It is useful.** A person or an agent changes the code safely, on the strength of the types. `sigfactory check` runs with Steep or scarp, and every line it prints is a real fault of the code or a real gap in what the application states. A false "may be nil" is a bug of sigfactory, even when the type that caused it is right. A refactoring tool can rename nine of ten of the names that the application is free to change.
2. **Every place has a type.** sigfactory derives the types that the code shows. An agent writes the rest. A person writes almost none.
3. **What the types take on trust is little and weak.** sigfactory lists, by line, every place where a written type can break. What can be closed is closed. A person reads only the premises about the application that are left. A fact about a gem or Ruby is checked once against its source.

An agent can write a type in every place without sigfactory. What sigfactory adds is the third point: a complete and short list of what those types believe.

### Derived types and promised types

| | Derived | Promised |
| --- | --- | --- |
| Who writes it | sigfactory | An agent or a person, in the application's own signature files |
| What it stands on | The code, the booted application, and the contracts on library methods | The word of its writer: nothing else arrives here |
| When it is true | For every value the code can hold there, under premises that sigfactory names | When every leak of it, and of the promises it leans on, is closed or the premise there holds |

The two are always shown and counted apart, and a promise never counts as derived.
A type that sigfactory derives only because a promise stands somewhere else rests on that promise, and is not counted as derived from the code alone.
"Proved" is a third word, kept for what Lean proves.

A **leak** is a place where a promise can break: a call that hands over a value with no type, a read that may come before the first write, code that nobody read. [Types written as promises](../verification/promises/README.md) lists the kinds, with a Lean proof that the list is complete in its model.
A **premise** is what somebody has to believe because a leak stays open, or because a derived type stands on it. Several leaks can come down to one premise.
A weak premise is one that a reader can judge at a glance and that ordinary code does not break, such as "no gem replaces this reader of Rails". "This method is only called with a User" is a strong one.
Premises are of two kinds, and each kind has a list of its own:

- **About the application.** What its own code, its data, or its callers do. Nobody can settle these once for every application, so a person reads them.
- **About a gem or Ruby.** What the code of a library does, such as "this method of Active Record never gives nil". It is checked once against the source of the version in the application's lock, and the lines that show it are written beside it. From then on it can serve every application on that version. Another version is checked again.

A fact about a gem or Ruby that nobody has checked so stands in the application's list and is counted there. So does a premise that speaks of both. Moving a premise to the other list takes the lines of the source, never a word.

There are three ways to deal with a leak:

- **Give the value a type**, by a derived type or by another promise. The leaks of that promise then count too.
- **Check the value** where it leaks, with one line in the application's code, such as `raise TypeError unless User === user`. The check goes at the leak and not everywhere. [Which check closes a leak](../verification/promises/README.md#which-check-closes-a-leak) says how to write it.
- **Leave it open**, and its premise goes on one of the two lists above.

sigfactory and an agent may offer a check or another change to the application's code. They never make one that nobody asked for, and a check never refuses a value that the application takes in its normal work.

### What does not change to raise a number

- **No wrong type.** A derived type is never narrower than the truth. A promise is written only where its writer has a reason in the code to believe it, and one that is known to break is corrected or removed. Where the writer does not know, the place stays `untyped` with its reason.
- **No type wider than what is known.** An empty or trivially wide type, written only so that a place does not count as `untyped`, is forbidden as a wrong type is.
- **No type from watching the application run**, in its tests or in production. What a test saw can show that a type is wrong, or stand beside a question to a person. It is never the reason for a type, derived or promised.
- **Rails first.** A plain Ruby project, a library's new release on the day it comes out, and a 1.0 release come after the rename measure below passes 80% on the targets.

### The first milestone (provisional)

On Writebook and on Campfire:

- every place has a type, derived or promised;
- the application's own tests pass as they did before any check was added;
- the premises about the application itself that are left for a person to read are at most 1% of its places that can take a type;
- every fact about a gem or Ruby that the types rest on is checked against the source of the locked version, with the lines that show it. One that is not checked counts among those premises.

The 1% is per application, since a larger one leaves more for a person to read. It is the premises left for a person, divided by the places that can take a type: every method result, parameter, and instance variable that the last line of `sigfactory check` counts, in any form, the `untyped` ones included. Both counts are taken of the same code with the same signatures, and both are shown beside the share with the day they were taken, as in `6 of 900 (0.7%)`.
The share leaves out the checked facts about gems and Ruby, since their number says how many libraries an application uses and not how much its own code leaves open.

## What a type says

Ruby code often knows what a value must do before it knows what the value is. So a type says one of these:

| Form | What is written | What it says |
| --- | --- | --- |
| Class | A class, a union of classes, or a literal | Which values can be there |
| Interface | An interface that names methods and no class | What every value there must answer |
| `untyped` | `untyped`, with its reason | Nothing yet |

sigfactory writes the most that it knows: the class, else the interface, else `untyped`. An interface is a true statement and not a weaker class, and the counts name it apart. So do they name `void`, `bool`, and the other forms that say how a value is used.
`top` is written for one kind of place alone: a parameter where every read in the body was followed and the body asks nothing of the value, as `formal` in `def greeting(formal) = formal ? "Good evening" : "Hi"`. Where the body calls only what every object answers, as `"Dear #{name},"` calls `to_s` on `name`, the interface of those methods is written. A parameter that nobody could follow stays `untyped`.

An interface does not say which class a receiver is, so it does not help a rename. A place with an interface has a type, and the cause that keeps its class unknown stays in the list.

## Where types come from

A derived type comes from one of three places. Each says what is true, as narrow as it can know, or leaves the place `untyped` with its reason.

1. **The booted application's facts.** Columns, associations, enums, routes, the classes and modules of the application's code and where each method is defined. Reflect reads them in the booted application.
2. **Contracts on library methods.** A contract says what a public method of a library takes and returns, in the words of the application's facts. sigfactory ships a contract only where it stands on the method bodies the application's lock holds ([the premise sigfactory adds](#the-premise-sigfactory-adds)).
3. **The application's own code, in the order it depends on itself.** Once the facts and the contracts type some values, the checker types more: the result of a method from its body, an instance variable from what is written to it, a parameter from what every caller passes. Each newly typed method types the code that calls it. sigfactory asks the checker, writes what it settled, and asks again until nothing changes. A type is written only where every way into it is seen: an instance variable only where every read follows a write, a parameter only where every call is seen and every argument is typed.

A promised type comes from a fourth: **an agent or a person, for what sigfactory does not derive.** Data from outside the application (parsed JSON, a value a request carries), a name made at run time, and code that no rule reads yet. sigfactory reports where a type was first lost and how many calls a type there would settle, so the lines that matter most are written first.
A type that takes study to work out, or that must change when the code around it changes, is better derived than promised. Where many promises of one shape are needed, that shape is a candidate for a rule.

The templates are part of the application's code. A method a template calls, and a value a template reads, count as calls the checker must see.

sigfactory derives no type under the condition that the application is written another way. It reads the code as it stands. A check that is already in the code is code like any other, whoever put it there, and gives the type that it shows.

### What a body asks of a value

How a body uses a value says what the value needs, and never which class it is. "It calls `downcase`, so it is a String" is a guess, and sigfactory never writes it. A class that happens to have every method the body calls may be shown as a question.

- **What every run asks is an interface.** "Every run of this body calls `downcase` on it" is a fact about the body, and sigfactory may write it on the parameter: a demand on the callers that names no class and gives no other value a type. Where every run only hands the value on, unchanged, to a place whose type is known, as `def generate!(scope:) = create!(scope: scope)` does, the demand is the type of that place.
- **What only some runs ask is `interface | untyped`.** In `def flag(person) = (person.verified? if Date.current.monday?)`, the parameter is `_May_need_verified | untyped`: the code may ask `verified?` of the value, and a value without it is no mistake. Steep and scarp read the form as `untyped`, so it refuses no call. It counts as `untyped`, with a note that the place has a hint, so the place still waits for a type.
- **What the object asks later is a weaker statement.** Where `initialize` only keeps the value, and every run of a public method of the object calls a method on it, as `from_address` does with `@env["MAILER_FROM_ADDRESS"]`, the interface says what the object needs. An object can be made with another value and never used, so this is counted in a row of its own, and it never refuses a call.

The name of the interface tells the first two apart: `_Needs_` is what every run asks, and `_May_need_` is what some run may ask. The rule is the same for a parameter, an instance variable, and the result of a method.

## The ideal for derived types

Deriving works for any application, on any release of Rails and of its other gems.
For that, sigfactory holds no signature files for gems, and it does not change when a library has a new release.
It holds a small set of axioms and a way to derive the rest from them, on the application's own machine:

- **Axioms.** What Ruby's core and its standard library do, as the signatures that come with RBS itself say, and rules that give the type of a piece of code from its shape: a reader, a delegation, a lookup in a table. Each rule is proved once in Lean, for every code of that shape.
- **Facts.** What the booted application and its locked gems are.
- **Theorems.** The application's derived signatures. Each one follows from the axioms and the facts, with evidence that a second person or agent can check.

In this picture nothing is about one gem or one version, so the same sigfactory serves every application.

### Where the ideal stops

Ruby's core does not say that the keys of `where` are the columns of a table.
That meaning is in the code of Rails, behind metaprogramming, and a small set of shape rules does not reach it.
Measured on 2026-12-14 on the four locks of the shop, CodeTriage, Lobsters, and Writebook: the contracts read 326 bodies of 278 library methods.
Read with Prism, 23 of the bodies only return a value or forward one call, and those are what shape rules settle alone. 83 are small: 5 calls or fewer, with no block and no `super`. 220 are larger, or use `define_method`, `class_eval`, or `send`.

### The premise sigfactory adds

sigfactory adds one kind of axiom that the ideal does not have: **what a part of the public API of Rails means**.
A contract states it, such as "the keys of `where` are the columns of the model's table", with a Lean model of the rule.
This is knowledge of Rails, and sigfactory holds it. The public API changes slowly and with notice, so this knowledge does not follow each release.

Four rules keep the work near the ideal:

1. **A contract is about the public API.** It says what a public method takes and returns in the words of the application's facts. It does not say how Rails writes the method.
2. **The application's own gems decide whether a contract applies.** A contract is keyed on the method bodies it stands on, never on a gem version. Where the application's lock holds another body, or the application or a gem puts another method ahead of it, or the application writes what the method reads, the type becomes `untyped`. It never becomes wrong. One premise is taken without a check, for the values a library holds: [no code replaces one in a way that hides the name of what it writes](signatures/README.md#the-premise-on-values-a-library-holds). Each type that rests on it carries the sentence.
3. **Reading the internals is a grade, not a gate.** A conformance shows the behavior for the inputs it tried. A body of an internal method that a person or an agent read against the contract moves the claim toward every input. So does a shape rule, by machine, wherever the code has a shape it knows. A contract with neither still applies when its conformance passes, and its record says which grade it has.
4. **What has no contract stays exact in shape and `untyped` in type.** A gem that no contract names gets its classes, modules, and methods from the booted application, with `untyped` for what is not known.

A conformance writes only what it made: a database in memory, tables of its own in a database that the run names, and the output folder. It does not read or write the application's data.

A user's machine runs no conformance and no Lean (decided 2026-12-14). Both run where sigfactory is built. On the user's machine sigfactory reads the bodies in the application's lock as text and compares their digests with the bodies a contract was checked for. A method written in C and a value a database returns are keyed on the Ruby and on the adapter; the application's configuration, schema, and routes are facts read from the booted application.

[The verification plan](../verification/PLAN.md) says which of these rules the pipeline holds today.

## Verified RBS Generation

For each rule that contributes a type, state the premises that justify the
claim, prove the rule over arbitrary inputs, and check that the generated
signatures carry that claim. For rules selecting among candidates, also
specify which justified types must survive. Track the boundary between proof,
observation and trust in [Verified RBS Generation](verified-rbs-generation.md).
Use the same target applications and yardstick below to choose and evaluate
each extension.

## The yardstick

Five measures say how far an application is. A missing result is unknown and never zero.

| Measure | Goal | Measured today |
| --- | --- | --- |
| Places with a derived type | Together with the promised ones, every place | Yes, on all four targets |
| Places with a promised type | As above, always shown apart | Not yet. The targets are measured with no promises, and the last line of `sigfactory check` adds the two kinds up |
| Leaks open, and premises left for a person to read | No leak that a check or a type could close, premises about the application for at most 1% of its places, and every fact about a gem or Ruby checked against its source | Not yet. `sigfactory assumed` lists premises and the promises that a value with no type reaches, and no run counts the leaks of an application |
| False findings | 0 | Yes, on CodeTriage, Lobsters, and Writebook |
| Names that can be renamed safely | 90% of the free names | Yes, on the same three |

The numbers of today, with types from bodies on and no promise written:

| Target | Places with a derived type | False findings known | Places of findings with no verdict | Free names renamed |
| --- | ---: | ---: | ---: | ---: |
| CodeTriage | 456/670 (68%) | 3 | 1 | 181/246 (74%) |
| Lobsters | 1,076/1,621 (66%) | 25 | 82 | 442/637 (69%) |
| Writebook | 654/882 (74%) | 16 | 0 | 378/469 (81%) |
| Campfire | 870/1,529 (57%) | not measured | not measured | not measured |

The places are from the samples at `1a35ad72` on 2026-12-26, and the rest from the main run `2026-12-25T2208Z-44eb03f`. [The project page](https://meganemura.github.io/sigfactory/) has newer ones, and [Metrics](metrics.md) defines each number.

### Places with a type

The share is the places that are not `untyped`. Beside it stand the counts of each form (class or value, interface, `void`, `untyped`) per kind of place, since they say different things, and a change that adds parameters that take any value says how many.
A share is always given with its two parts, derived and promised. A type that is derived with the help of a promise is reported beside them, on neither side in silence.
A place that loses its type because the type was wrong is progress.

### Leaks and premises

Count, for each application, the leaks that are open, by line, and the premises that they and the derived types come down to. Give for each premise how many places rest on it, and whether it speaks of the application, a library, or Ruby.
Give two numbers: the premises about the application, with every unchecked fact about a gem or Ruby among them, and the facts about gems and Ruby that are checked. Only the first is held to [the 1%](#the-first-milestone-provisional), and the second is always shown beside it.
A premise is counted once, however many places rest on it. Joining two different premises into one sentence does not make the list shorter.
A premise that a check in the application settles, such as `raise TypeError unless User === user`, is no longer one and is not counted.
A promise with no leak of its own can still lean on one that leaks, so the two are counted together ([why](../verification/promises/README.md#a-line-with-no-leak-of-its-own-is-not-yet-true)).
What a tool could not read is a leak. A list that passes something over without a word is worse than a long one.

### False findings

The Targets workflow checks each application with everything on, its templates and tests included, and `verification/targets/ledger.rb` grades each place of a finding. A real fault is `real`, a wrong report is `false`, and a request for a type is `asks`. A reviewer who cannot decide marks the place `unsure`, and a place without a matching verdict is `ungraded`. Keep both groups visible until someone can decide.
A finding against a promise is graded the same way: where the promise is wrong, the finding is real.
`check` prints the kinds of finding with no `false` among the graded ones apart, with the count ([likely and needs review](commands/README.md#likely-and-needs-review)). A first `false` in such a kind takes it off the list, and the others are still counted and repaired.

### Safe renames

`renamable.rb` asks tydy which methods it can rename. For the goal, names fixed from outside, such as a constructor, a library hook, or an implicit route, are left out of both counts (`refusals.rb`): divide `free_renamable` by `methods - fixed_names`.
The measure stands on derived types alone, as before. A rename that needs a promise is only as safe as the promise, so those are to be counted apart.

## Target applications

The targets are public Rails applications, each pinned at a commit:

| Order | Application | License | Commit | Ruby in `app/` | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | [CodeTriage](https://github.com/codetriage/CodeTriage) | MIT | `b1041cb` | about 3,000 lines | Released Rails 8.1.4.1 and Postgres, 163 Ruby files (app, lib, config, test), 225 locked packages with Bundler, all with checksums |
| 2 | [Lobsters](https://github.com/lobsters/lobsters) | BSD-3-Clause | `264d5897` | about 11,600 lines | Rails 8.1.4.1 and SQLite, 205 Ruby files (app, lib, config, test), 180 locked packages, all with checksums; tests in RSpec |
| 3 | [Writebook](https://github.com/basecamp/writebook) | MIT | `45422f2` | about 4,700 lines | Rails from GitHub at `439aad5` (8.2.0.alpha), SQLite, 227 Ruby files, 132 locked packages, 2 git sources |
| 4 | [Campfire](https://github.com/basecamp/once-campfire) | MIT | `8a58768` | about 6,400 lines | Rails from GitHub at `439aad5`, 385 Ruby files, 144 locked packages, 5 git sources |

A result on any of them can be checked by anyone with the same commit, so progress is reported on them.
A target is added only after the rename measure passes 80% on the ones before it.
The invented shop under `test/fixture/shop` stays as the regression fixture: the smoke run and the existing conformances keep passing on it.
The [daily metrics](../verification/metrics/README.md) measure how far the Lean models reach.

## The order of the work

1. **Correct what is wrong.** A wrong type, derived or promised, and a false finding come before any new type.
2. **List every leak.** The list has to be complete before its length says anything.
3. **Write what is missing, and close what leaks.** Take first the line on which the most places rest. After a check is added, read the new leaks too: a value that has a type now shows what lies behind it.
4. **Weaken what is left.** Replace a strong premise by a weaker one, or by a contract or a rule where the same premise returns in more than one application.
5. **Derive more.** A new rule or contract is chosen by the promises and the premises it makes needless, or by the names it makes safe to rename. It gives a type only where it is right for every value.

Before 1.0, the right shape wins over compatibility: an output line, a JSON layout, a facts format, a command, or a setting changes when a better one is found, and the change is written in `CHANGELOG.md`.

## Evidence

- Use Lean 4 to specify each rule a contract rests on, independently of the Ruby that writes the types. Prove what acceptance by the executable checker establishes, and check that the evidence extracted from the actual program supplies its premises. A Lean theorem earns its place by proving a law over every input the contract reads; one that restates a definition, or is read by nothing, goes.
- A Lean proof establishes a property of its model under its premises. A conformance establishes behavior for the observed cases. Report both and name the assumptions that connect them.
- Check representative calls and counterexamples in Ruby. Keep the cases that tell valid behavior from an appealing but wrong contract.
- Keep uncertain dispatch, missing sources, native code, and unverified types visible with their reasons.
- A refactoring has, besides the type facts, a behavior obligation for the particular edit: dispatch, evaluation order, effects, and exceptions.

The [verification plan](../verification/PLAN.md) records the current priority. The [experiment notes](../verification/README.md) hold reproduction commands and findings. The [repository skill](../.agents/skills/sigfactory-lean-verification/SKILL.md) gives the procedure for repeating and extending the work.

[Related work](related-work.md) gives the full reference of each work that this design takes an idea from, and says where sigfactory differs.
