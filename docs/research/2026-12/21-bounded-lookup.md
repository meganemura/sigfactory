# Joint evidence for bounded dispatch and prepended methods

A dynamic send and two prepends can each prevent a body from providing
evidence. Resolving just the selector left the other two blockers in
place. The earlier broad experiment ignored all three. Can we recover
its gain while retaining collisions with methods actually in a module?

## Local replay

Use Campfire 8a58768a, a partial booted sample, Ruby 3.4 and scarp,
with body inference enabled in both copies. Use the gem at 84490c9e
based on 1873f9d5. Set SIGFACTORY_LOOKUP_PREMISE to 0 and 1, then run
bundle exec sigfactory rbs, stats --frozen --json and check --json
--no-baseline --frozen. Compare declarations against the same app and
lib outline. Group diagnostics by source position, ID and severity.

| Quantity | Bodies | Bodies plus hypothesis |
|---|---:|---:|
| Return | 30/888 | 169/888 |
| Parameter | 12/484 | 18/484 |
| Instance variable | 24/151 | 26/151 |
| Combined | 66/1523 | 213/1523 |
| Typed call | 3277/5254 | 3321/5254 |
| Error call | 67 | 85 |
| Rounds | 3 | 6 |

The generation log counts 144 body methods in the experiment. The
outline matches 169 emitted returns, including downstream effects.
These populations differ. The 147 extra slots include six parameters
and cannot be added to the separate yield relay result. One check
interruption remained on each side. Diagnostics went from 97 to 114,
adding 18 NoMethod errors and removing one warning. Fourteen involve
nullable receivers and four involve URI unions. False findings have
not been adjudicated. No shipped gain is claimed.

## Evidence and counterexamples

Read the selectors of direct calls passing a literal first or last
into a required, unchanged parameter of a singleton wrapper. Require
boot and source agreement on simple module names, preserving private
definitions and matching names against any owner. There are 869
blocked path and line keys in the control. Eight remain, including
six collisions missed by the broad hypothesis. Both generated trees
match their corresponding earlier experimental trees byte for byte.

Subsequent checks reject aliases, method references, binding writes,
callback hooks and application replacements of the selector or
dispatch methods. A wildcard attribute macro can appear to define
every name. For the effect check alone, require an observed owner
and a simple constant splat before inspecting its booted methods.
Keep the wildcard in the original replacement inventory. The static
screen still leaves eight blocked keys. This alone does not establish
a gain on the stricter revision.

MixinFootprint.boundedCalls requires coverage of all actual invocations.
MixinFootprint.selected additionally needs an independent target snapshot.
Direct callers do not establish either premise. External dispatch, a
custom library receiver, a rebound constant or a module changed after
boot can invalidate the result. Keep the experiment disabled. Next
obtain receiver and method identity evidence, invalidate on changed
paths and compare the remaining caller effects with the ordinary run.

## Confirmation after guard changes

Repeating generation at 513340ab reproduced the enabled 84490c9e RBS
tree byte for byte. Frozen stats recorded 3321 typed and 85 error calls
out of 5254. The 114 diagnostic positions, IDs and severities matched.
One added parameter has a Hash with an unknown value type. The metric
counts outer types and does not imply that every nested type is known.

The two experimental sets of six new parameters have distinct keys
when indexed by owner, method and parameter. Neither lost a previously
typed parameter. This comparison alone cannot establish joint behavior.

## A selector hidden by super

A subclass can receive a literal selector and pass a different one
to its ancestor through super. Prism represents this edge separately
from CallNode. A fixture with two direct literal selectors and one
rewriting subclass incorrectly discharged the computed dispatch at
5265acec. Keep the wildcard when a same-name method contains explicit
or forwarding super. A differently named override leaves the candidate
intact. This intentionally loses precision across unrelated owners.
Dynamic method installation and callers outside the inventory remain
open assumptions.

Six focused tests passed with 39 assertions. Replaying the source
inventory with Campfire 8a58768a and the saved app facts still leaves
eight of 869 blocked keys. This is a local screen. It does not count
additional declarations or establish actual dispatch.

## Reusing the dispatch premise for controller contracts

In the ee8d5b4c local Campfire run, reasons for untyped results name
redirect_to 55 times and head 22 times. These are candidate mentions.
Some calls can still miss the typed overload or end in another
unresolved branch. All four redirect_to body digests match the
shipped Action Pack contract. The ordinary late-mixin screen blocks
the contract at the computed selector. Two further prepend rows block
the same names in the definition inventory.

Experiment with SIGFACTORY_LOOKUP_CONTRACTS=1 alongside
SIGFACTORY_LOOKUP_PREMISE=1 for three closed Action Pack instance
contracts. Reuse the guarded inventory and exempt only the removed
public_send at its source path and byte offset from late mixin checks.
The existing body digest, dispatch and overload checks still apply.
A second mixer on the same line, a deferred prepend, a custom target
or an unknown selector still withholds the contract. Seven tests pass
with 55 assertions. External calls and a changed implementation of
the selected method could invalidate both inference layers. Verify
needs to check composition under a shared stable target premise.
Keep the experiment disabled. Compare against 932834b8 with the same
yield and lookup switches before attributing any gains.

## Showing the contract assumption

The controller contract is available in the first skeleton, before
the body rounds can record H_lookup. Carry the first original
blocking location alongside the writer evidence only when the ordinary
screen would have withheld the member and the conditional one clears
all its names. Annotate the surviving instance declaration and include
that location in the assumptions report. A changed library digest
still suppresses both the type and its marker.

The invented controller contract regression passed 11 assertions
including RBS parsing. A separate writer replay used saved Campfire
facts, app and lib sources, shipped contracts and no collection.
With an empty declaration table only head survived. Reading Ruby
core with RBS::EnvironmentLoader enabled all three assumptions,
including the two redirect overloads. The empty table is unsuitable
as a substitute for CLI library loading. At 5c4ffa81 the experimental
CLI wrote all three contracts before this annotation change. This
evidence concerns library signatures only. The number of application
declarations is a separate measurement.

## Local controller result comparison

Campfire 8a58768a, Ruby 3.4, scarp, partial Rails boot, identical app
and lib inventory. Both runs use body inference, SIGFACTORY_LOOKUP_PREMISE=1
and SIGFACTORY_YIELD_INPUT=1. Run bundle exec ruby with Verify's
692be66b relay_rounds.rb preloaded and the checkout's exe/sigfactory
rbs. Add SIGFACTORY_LOOKUP_CONTRACTS=1 on 5c4ffa81. Both converged in
seven rounds with unchanged relay rows. Measure the generated RBS
against source declarations. The annotation follow-up at 0236c34d
is outside this comparison.

| Run | Returns /888 | Parameters /484 | Fields /151 | Total /1523 |
|---|---:|---:|---:|---:|
| 932834b8 | 175 | 24 | 26 | 225 (14.77%) |
| 5c4ffa81 | 227 | 24 | 26 | 277 (18.19%) |

Compare decisions by owner, side and method, retaining parameter and
variable names for those categories. No previously typed decision was
lost or changed. The 52 additional returns comprise 29 Integer, ten
nullable Integer, one true and twelve nullable true. Of the original
55 redirect_to explanations 38 gained types. Of 22 head explanations
13 gained types. One additional conditional caller now returns a
nullable Integer through an application method. Keep the remaining
26 direct candidates unresolved until their other blockers are known.

For the control, frozen stats report 3330/5254 typed calls and 85
error calls. The diagnostic multiset matches ee8d5b4c by location,
ID and severity, including one interruption. Paired diagnostic and
call comparisons for the new rule are pending. This is a default-off
experiment. No ordinary main delta or false finding count follows.
