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
