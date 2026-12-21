# What survives a dispatch arity check?

## Scope and hypothesis

On sigfactory 8a5069d0, do unresolved sends hide usable private parameter
types? Can removing a single impossible call also type a reader?

This is a static sensitivity experiment. For each submodule below, copy
only app/ into lib/ of a fresh plain project with one minimal gemspec
named for the target. Use Ruby 3.4.10 and the repository bundle, run
the checkout's exe/sigfactory init, append
`Sigfactory.types_from_bodies = true` to config/sigfactory.rb, then run
rbs and stats --json. No Rails boot, application signatures, collection
or verification evidence were supplied. This omits framework facts and
changes which definitions and calls are visible. Do not use these numbers
as a Rails baseline or as a comparison to the Targets workflow.

| Target and pin | Results | Parameters | Ivars | All slots | stats methods | Typed calls / all | Error calls | rbs s | Peak KiB through rbs |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Lobsters 264d5897 | 83/765 | 2/40 | 13/214 | 98/1019 | 90/832 | 1285/9777 | 3241 | 66.2 | 217048 |
| CodeTriage b1041cb9 | 28/290 | 3/76 | 22/103 | 53/469 | 46/313 | 460/1938 | 513 | 44.9 | 93584 |
| Campfire 8a58768a | 2/527 | 0/174 | 6/108 | 8/809 | 19/774 | 956/4739 | 1539 | 53.3 | 122420 |
| Writebook 45422f2d | 51/473 | 0/70 | 0/50 | 51/593 | 56/526 | 840/3216 | 1081 | 52.8 | 106424 |

Slots.report counts decisions recorded in results.json. It counts only
parameters considered by inference. The pooled figures are 164/2055,
5/360 and 41/475, or 210/2890 (7.27%). A non-untyped outer type can
still have unknown elements. Stats counts return signatures on checked
methods and sums typed, untyped and error calls across files. All call
runs finished. Verified coverage and adjudicated false findings are
unavailable. Error calls alone cannot identify false findings.
Times are single concurrent wall-clock samples. Memory is the highest
child ru_maxrss across init and rbs per project.

## Two interventions

Copy the baseline project separately for each intervention and repeat
rbs and stats with only the indicated environment variable enabled.
Compare results.json with bin/typediff and inspect sig/sigfactory.

* CodeTriage had 39 unresolved call refusals for parameters.
  SIGFACTORY_NEW_SHAPE=1 added one Integer keyword, one nullable Integer
  ivar and its nullable reader (56/469). Calls stayed at 460/1938.
  See [plan 6](../plan-6-inference.md) for the assumptions about direct
  construction. An override can rewrite arguments before initialization.
* Writebook had 65 parameter refusals attributed to computed sends.
  SIGFACTORY_SEND_ARITY=1 added six parameters (57/593). Three were
  Symbols and three contained ten URI alternatives. One existing Array
  result gained nullable String elements. Typed calls rose by 12 and
  error calls by four. The latter need review before any rollout.
* Campfire had 272 slots attributed to dynamic replacement. Rejecting a
  call to a particular method by count does not exclude code evaluation
  or a change to dispatch. Lobsters had 71 slots attributed to untyped
  body values, of which 68 had no other recorded cause. Cause counts
  describe blockers, not predicted gains.

## Counterexample and proof boundary

A primitive send with only a selector cannot supply a required positional
argument. An override can call super with an extra String. In SA12 both
Steep and scarp inferred Integer for the private identity method with
the experiment enabled and observed a String. Both left it untyped with
the experiment disabled. The guard withdraws the arity shortcut across
checked files when a direct dispatcher definition is visible. Both
checkers now leave SA12 untyped with the switch enabled.

This deliberately loses precision for unrelated definitions. Absence
of a visible def does not establish primitive dispatch. Aliases, dynamic
definitions, external code and forwarding still require separate evidence.
The next proof obligation is to connect effective dispatch to Ruby
argument binding before excluding a candidate. Keep both experiments
disabled by default.

## Replay after the guard

With SEND_ARITY enabled, the Writebook RBS directory was byte-identical
before and after the guard. The replay retained 57/593 slots and 852/3216
typed calls. Against the same init baseline, sigfactory check exited 1
both with the switch disabled (one warning) and enabled (one warning and
four errors). Three additional calls require Active Support methods absent
from this static setup. One requires narrowing a nullable receiver.
Recheck with the booted framework before classifying these findings.
There is no measured gain for default users from this guard.

## Rails replay on main

Main moved to f4a0ad8b during the experiment. Repeating rbs and stats
on the four static projects gave identical generated RBS and counts.
The later main 69f9cb6e has identical lib/, exe/ and Gemfile.lock.

For two test boots, use the target pins above, Ruby 3.4.10 on Linux,
Bundler 4.0.18, Steep 2.1.0, scarp 0.3.3 and RBS 4.2.0. Use disposable
copies, the target preparation script's anchored dependencies, test
schemas and libvips 8.16.1. Campfire's lock checksum for Bundler was
updated to the running Bundler. Limit the copied lock to x86_64-linux
for local gem installation. Adding the checkout and scarp upgraded
Writebook's RBS from 4.0.3. No application RBS or collection was added.
Run bundle exec sigfactory init and stats --json, then enable
types_from_bodies, run rbs and repeat stats. The two boots ran
concurrently. These are local observations outside the official series.

| App and setting | stats methods | Typed calls | Error calls | init or rbs seconds / peak KiB | stats seconds / peak KiB |
|---|---:|---:|---:|---:|---:|
| Writebook default | 6/544 | 2345/3322 | 19 | 218.5 / 562096 | 49.2 / 560584 |
| Writebook bodies | 171/544 | 2416/3322 | 34 | 157.7 / 562192 | 47.3 / 561920 |
| Campfire default | 27/888 | 3269/5254 | 34 | 227.8 / 861824 | 60.3 / 859540 |
| Campfire bodies | 30/888 | 3277/5254 | 67 | 191.2 / 861000 | 125.5 / 860788 |

The checked sets contain 117 and 190 files respectively. Campfire init
reported one Steep interruption despite stats reporting zero unread
files. Treat its call counts as potentially partial. Verified coverage
is unavailable for both. No false finding rate can be inferred from
the unreviewed errors. Peak RSS is RUSAGE_CHILDREN.ru_maxrss from a
fresh wrapper per command. Init also creates a baseline and checks code.

Default init produced no results.json. With bodies enabled, Writebook
had 181/601 results, 0/74 parameters and 0/138 variables. Campfire had
3/946, 12/255 and 30/252. Together that is 226/2266 recorded decisions
(9.97%). This denominator differs from stats and excludes the two
other targets. No four-app Rails rate is available.

One computed dispatch directly blocked 837 Campfire method decisions.
An observed list of literal callers cannot close a public entry. The
next test needs evidence of both the selector domain and the effective
dispatcher. The [primitive send model](https://github.com/meganemura/sigfactory/blob/69f9cb6e/verification/lean/PrimitiveSend.lean)
retains unknown routes. Its binding result alone cannot exclude mutation.

## Memoization cross-check

On f4a0ad8b, repeat the plain CodeTriage setup with app/ and lib/ under
lib/ and compare SIGFACTORY_IVAR_MEMO=0 and 1 from the same init output.
Typed methods rose from 53 to 60 of 359, typed calls from 543 to 558
of 2116 and error calls from 521 to 522. Seven result decisions changed
from unknown to named classes. The additional diagnostic concerns a
method absent from the generated receiver and its parent. A static
inventory cannot rule out runtime additions. Keep the switch off until
constructor resolution, writes and dispatch are supported by evidence.

## Booted dispatch comparison

Copy the Writebook bodies run, keep the init baseline, set
SIGFACTORY_SEND_ARITY=1 and rerun rbs, stats --json and check.
On f4a0ad8b this changed parameters from 0/74 to 11/74 and total slots
from 181/813 to 192/813. No result or variable gained or lost a type.
One array acquired nullable String elements. Typed calls rose from
2416 to 2439 of 3322, while error calls rose from 34 to 35. The
checked-method ratio stayed at 171/544. The number of diagnostics
outside the baseline fell from 18 to 17. Both checks exited 1. These
counts measure different things. Campfire's bodies check also exited
1 with 27 diagnostics including a Steep interruption.

Keep the selector experiment opt-in. Three of the eleven parameters
still carry ten URI alternatives and the evidence for a primitive
dispatcher is incomplete. The replay measures the existing experiment
on main. The guard above only removes a known counterexample.

The shop smoke run on the guard branch verified 33 dependency
declarations before the portable NeverBlank probe failed. The combined
signature declared the same zoned time predicate with both bool and
false results. The partial run supplies no application verification
credit.
