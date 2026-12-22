# Where do an app's calls wait for a type, and what exact evidence would give it?

A call on a value of unknown type is where a type is missed most: the checker cannot refuse a misspelled name there, and an editor cannot complete one.
Here we follow each such call back to every place where its type is lost, group the places by the rule or contract that is missing, and measure the largest groups with the real checker.
Only evidence that decides a type counts: arguments of every caller, writes to a variable, a library's own code. A name such as `user` is no evidence ([why](22-ordinary-ruby.md)).

The scripts are `waiting.rb`, `receivers.rb`, `useful.rb`, and `grant.rb` in [verification/opportunity](../../../verification/opportunity/README.md). The numbers are in [22-where-app-calls-wait.json](22-where-app-calls-wait.json).

## Setup

- Code: `688acc43` with types from bodies on. Checker: scarp. Apps: the revisions of [22-opportunities.md](22-opportunities.md).
- Unit: a **typed receiver**, a call in `app/` or `lib/` on a value (no constant, no bare self) whose type the checker knows. 4,323 of 10,616 are typed, so 6,293 wait. Templates are not counted.
- **Every gain below is a ceiling.** The missing type was written by hand and the rounds and the checker then ran. Nothing here is proved, and no signature written this way is a result of sigfactory.

## What would each group give?

| What is missing | CodeTriage | Writebook | Campfire | Lobsters | All |
| --- | ---: | ---: | ---: | ---: | ---: |
| 25 small types of library methods | +51 | +33 | +106 | +144 | **+334** |
| Arguments of jobs and mailers | +45 | – | – | +126 | **+171** |
| Variables that wait for each other | – | – | – | +137 | **+137** |
| The block of `respond_to` | +4 | +38 | +6 | +83 | **+131** |
| A def that ends with a read of `x ||= v` | 0 | 0 | 0 | +62 | **+62** |
| `Current.user` | – | +10 | +44 | – | **+54** |
| All together | 539 | 733 | 825 | 3,133 | **5,230** |
| Before | 439 | 641 | 669 | 2,574 | 4,323 |

A dash means that we did not run it, since few or no calls wait there. All together takes 41% to 49%.
The last two rows are totals. The joint runs of Writebook and Campfire hold no job arguments. Those of CodeTriage and Lobsters also switch on `CLOSED_WORLD`, as the job runs do.

## Does the checker then type more results?

**Hypothesis.** A typed receiver gives a typed result.

**Result.** Often not. The checker counts a call on `User | nil` as an error, and it is still untyped afterwards. The same runs, by the checker's own count:

| What is missing | Typed receivers | Typed results | New errors |
| --- | ---: | ---: | ---: |
| 25 small types of library methods | +334 | **+163** | 174 |
| Arguments of jobs and mailers | +171 | **+158** | 13 |
| Variables that wait for each other | +137 | **+23** | 114 |
| A def that ends with a read of `x ||= v` | +62 | **+18** | 44 |
| `Current.user` | +54 | **+7** | 47 |
| The block of `respond_to` | +131 | **0** | 127 |

For the library types and `respond_to`, most errors come from our empty classes, so their gains are lower bounds.
For the variables, 113 of the 114 errors say that a value may be nil: a login check in a callback removes the nil, and no rule here follows it.

## What blocks each group?

- **Small library types.** `Time.current.year`, `Rails.cache.read(key)`, `response.headers["X"]`. Each needs a short proof of its own. Several return a class that no signature declares today, so the class has to come with the contract. We declared such a class empty, which makes the checker refuse calls on it: 286 of the 498 new messages of the first joint run are of this kind and would not appear with a real signature.
- **Jobs and mailers.** `NotifyJob.perform_later(order)` hands `order` to `perform`. The contract has to say that Active Job passes the arguments on, and that a record comes back as a record of its class. Three more locks follow: `perform` overrides a method of Active Job, `perform(*orders)` needs the type of an element, and a test may name the methods. `CLOSED_WORLD` assumes that no unread code calls a public method. An exact rule has to show that for `perform` alone. In one app a base class swaps an id for its record in `around_perform`, and no caller shows the type there.
- **Variables that wait for each other.** `@user = @draft` in one method and `@draft = @user.dup` in another. The rounds start from "unknown", so each waits for the other for ever, although every other write is a `User` or nil. The least solution from the known writes is `User | nil`. In our run each write had a type inside the one we assumed, so the assumption confirms itself there. The general rule needs a proof.
  A second lock sits behind it: one `include Factory[:x]` in any class takes the type of each variable that some module writes, in every class. Adding the module's own write type would be enough.
- **`respond_to`.** The block gets Action Controller's collector. One contract types `format` everywhere.
- **`x ||= v`.** The checker types the write alone, without the old value, so a def that ends with the write must stay untyped. A def that reads the local afterwards gets both, and is held for no reason.
- **`Current.user`.** Its type is what the app's code writes to it. Nothing outside may write it.

## What is not worth starting?

- **A computed `public_send`** stands in the way of 872 calls. We rewrote the one line of Campfire that does it: +0. Each of those calls has another lock behind it.
- **Reading the templates**, so that the callers of view helpers are known: +0 in all four apps. The rounds still refuse a helper that a view mixes in. 203 calls wait only for helper arguments, so a rule for that has to come first.
- **Outside data.** About 670 calls wait only for a value of `params`, a JSON text, or an HTML page. No code of the app decides those.

## Limits

- The groups come from a trace, and it explains no reason for 130 of the waiting calls.
- "Waits only for" is an upper bound: a lock can hide another, as for the computed send.
- A typed receiver says that the type is known, not that the checker is more useful: 208 new messages of the first joint run say that a value may be nil.

## Decision and next test

- Start with the small library types and with the arguments of jobs. The variables that wait for each other pay only together with a rule for a callback that removes nil.
- Measure each contract again when it is proved, against the ceiling here.
