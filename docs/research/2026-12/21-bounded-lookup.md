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

## Indirect wrapper access

A wrapper can be reached through a computed selector even when its
name never occurs as a literal. A synthetic Active Support control
invoked a three-argument wrapper around public_send. The visible
direct call took first(1) from [1, 2] and returned [1]. A call via
try with a computed wrapper name passed drop and returned [2].
The earlier test on 4469f1a4 incorrectly accepted this caller set.
Retain the wildcard for another computed dispatcher, computed method
object, or a literal that hands off to another dispatcher. A literal
method object naming a different ordinary method is a positive control.

The focused suite passed 76 assertions in nine tests. The 190-file
partial Campfire 8a58768a app and lib inventory retained 8 blocked
keys from 869, as before. This only checks eligibility. No application
coverage gain follows from this test. Independent paired analysis on
4469f1a4 reported 45, 210, 45 and 271 typed internal decisions out
of 1453 for baseline, core, contracts and both. The interaction of 61
method decisions includes explicit switch dependencies. This is not
the 1523 declaration population. External callers, aliases outside the
inventory, mutable method tables and unknown dispatch still require
independent evidence. Leave the entire hypothesis disabled.

### Deferred calls through enumerators

On 8b7f10fc the computed-wrapper regression failed with the first
enumerator below. Iterating an enumerator dispatches the method named
at construction even when the method itself never yields.

```ruby
class Box
  def self.pick(items, key, n) = items.public_send(key, n)
end
p Box.pick([1, 2], :first, 1)                       # [1]
name = %w[pi ck].join.to_sym
p Box.enum_for(name, [1, 2], :drop, 1).each {}     # [2]
p Box.to_enum(name, [1, 2], :drop, 1).each {}      # [2]
```

Reject computed enumerator targets and dispatcher chains through
either spelling. A literal unrelated ordinary target remains eligible.
This conservative filter also rejects an omitted name, which could
implicitly invoke an each wrapper. It cannot establish caller closure
outside the checked source.

Nine tests passed with 80 assertions. The same 190-file Campfire
replay retained 8 of 869 blocked keys, unchanged from 8b7f10fc.
No default change or additional coverage is attributed to this guard.

### Indirect wrapper calls via symbol conversion

An explicit call to a wrapper with first is not evidence that all
entries use first or last. The following dispatch returns [2] on Ruby
even though the visible direct call returns [1].

```ruby
class Box
  def self.pick(items, key, n) = items.public_send(key, n)
end
def dispatch
  yield Box, [1, 2], :drop, 1
end
Box.pick([1, 2], :first, 1)
chosen = %w[pi ck].join.to_sym
dispatch(&chosen)
```

The first yielded argument is the receiver. The remaining arguments
reach the wrapper. Explicit to_proc has the same issue. On 7cf96f5f
the computed block case failed to retain the wildcard. Reuse the
existing computed_proc? screen and reject literal dispatcher symbols
in block passes or explicit conversions. A named block parameter
forwarded without rebinding introduces no new selector conversion.
Its origin still needs coverage. Ordinary literal symbols remain
eligible unless they name the wrapper or a dispatcher.

This only protects the disabled lookup experiment. It assumes ordinary
symbol conversion and a complete inventory of origins. It does not
establish external caller closure or stability of the target methods.

Run bundle exec ruby -Itest test/lookup_premise_test.rb. Ten tests
passed with 94 assertions. On the partial Campfire 8a58768a snapshot,
read the 190 Ruby files under app and lib with Redefined.definitions.
Redefined.reasons_for reported 869 keys before BoundedLookup.narrow
and eight after, unchanged from the previous experiment. This checks
retained eligibility, not the number of typed calls or a fresh boot.
