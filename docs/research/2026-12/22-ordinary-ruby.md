# What would ordinary Ruby give, if we took it for granted?

sigfactory gives a type only when nothing in Ruby can make it wrong. So a use of Ruby that almost no app has can hold back the types of every app.
Here we replace those guards by **named assumptions**, count what an app's author would gain, and then ask the apps' own tests whether the assumptions hold.

The scripts are `ordinary.rb`, `evidence.rb`, `useful.rb`, and `receivers.rb` in [verification/opportunity](../../../verification/opportunity/README.md).
The numbers are research numbers, and no signature written under an assumption is a result of sigfactory.

**Outcome: refused.** [The goals](../../goals.md) say that a type is exact or `untyped`, never close, and a name is a guess. No assumption of this page goes into sigfactory. The other assumptions gain two points together, so they are left alone too.
The page stays as a record of what was tried. The places it found are used in [22-where-app-calls-wait.md](22-where-app-calls-wait.md), where only exact evidence counts.

## Setup

- Code: `688acc43`, with types from bodies on. Checker: scarp.
- Apps: CodeTriage, Writebook, Lobsters, Campfire, at the revisions of [22-opportunities.md](22-opportunities.md).
- Unit: a **typed receiver**, a call in `app/` or `lib/` on a value (no constant, no bare self) whose type the checker knows. There it can refuse a misspelled name, and an editor can complete one. There are 10,616 such calls in the four apps. Templates are not counted.

## Do the guards cost much?

**Hypothesis.** The guards against rare Ruby are why many types are missing.

**Result.** No. Taking nine guards away at once gives 4,323 → 4,543 typed receivers, 41% → 43%.
Each alone, as typed receivers gained:

| Assumption | CodeTriage | Writebook | Lobsters | Campfire |
| --- | ---: | ---: | ---: | ---: |
| methods: no code replaces a method at run time | 0 | 0 | 0 | +59 |
| collections: a collection holds what the checker saw | +30 | 0 | +36 | +1 |
| variables: no code writes another object's variable | 0 | +18 | +9 | +7 |
| names: a name in the text is not a hidden call | 0 | +11 | +1 | 0 |
| overloads: an unknown argument takes the first overload | +2 | 0 | 0 | +8 |
| unknown: a call on an unknown value passes nothing new | +2 | 0 | 0 | +1 |
| assigned: a variable is written before it is read | +1 | 0 | +1 | +2 |
| public: no outside code calls with other types | 0 | 0 | 0 | 0 |
| gems: no gem changes what a contract types | 0 | 0 | 0 | 0 |

**Decision.** The loss is elsewhere: in values that nothing in the text types, such as a parameter whose callers are untyped too.

## Does a name say what the value is?

**Hypothesis.** `user` and `@user` hold a `User`. A reader of Ruby uses this all day.

**Experiment.** Where the checker knows the type of a receiver named after a model, compare the two. Then use the name as the type of variables and parameters that have none.

**Result.** The name was right for 207 of 210 receivers. As an assumption it gives the most by far. "Corrected" is the set after the next section, which adds `x ||= value` (an exact rule, below) and `find(id)` gives one record.

| Typed receivers | CodeTriage | Writebook | Lobsters | Campfire | All |
| --- | ---: | ---: | ---: | ---: | ---: |
| No assumption | 439 | 641 | 2,574 | 669 | 4,323 |
| Corrected set without names | 485 | 677 | 2,788 | 749 | 4,699 |
| Corrected set with names | 548 | 749 | 3,159 | 981 | 5,437 |
| Of all calls | 1,075 | 1,480 | 5,535 | 2,526 | 10,616 |

## Do the assumptions hold when the apps run?

**Experiment.** Run each app's own tests under sigtap, against the signatures written under the assumptions. All tests passed. Without an assumption, sigtap has one finding (Writebook, a record typed as maybe not saved).

**Counterexamples.** The first set, all nine and the names, broke:

| | CodeTriage | Writebook | Lobsters | Campfire |
| --- | ---: | ---: | ---: | ---: |
| Findings, first set | 3 | 8 | 24 | 16 |
| Findings, corrected set | 0 | 3 | 0 | not run |

- **Nil.** Most findings: a visitor who has not signed in passes `nil` for `user`. So a name now gives `User | nil`.
- **The first overload is a wrong guess.** `Float / unknown` was typed `BigDecimal`, and `Array(unknown)` the empty array. We dropped `overloads` and kept only `find` with one argument.
- **Data with the name of a model.** `message` in an importer is a Hash of a JSON file. So a name says nothing where the code reads the value as a Hash, a String, or an Array.
- **A column with the name of a model.** `username` is a String. Such names are left out.

Writebook's 3 are the finding it has without assumptions, one that follows from it, and a stand-in object in a test.

**Cost.** The checker says more: 555 → 1,288 messages in the four apps. Of the 809 new ones, 798 say that a value may be nil. These are true to the type and often no use to the author.

## Do gems use the unusual forms?

**Result for methods.** No. We looked up 2,313 methods of the apps in the booted apps. No gem had replaced one; one was defined twice by its own app.

**Result for variables.** Not settled. Seven gems write, on some other object, an instance variable whose name an app also uses. We did not check which objects those are.

**Decision.** The boot already shows a replaced method, so a check at boot can tell when such an assumption fails.

## Which exact rule did this find?

A def that ends by reading a local which `x ||= value` writes is always left untyped. The guard is right for a def that ends **with** such a write, since the checker types the write alone. A read afterwards has the type of both.
Following the value there gives Lobsters +62 (2,574 → 2,636) and nothing elsewhere. It needs no assumption, but nobody has proved it.

## Decision

- Names are not a source of types, with or without nil. 207 right of 210 is still three wrong types.
- None of the nine assumptions is built. `overloads` is false: see the counterexamples.
- The next question is which exact evidence gives the same places a type: [22-where-app-calls-wait.md](22-where-app-calls-wait.md).
- The tests cover what they run, so a finding of 0 is no proof. The corrected set was not run on Campfire.
