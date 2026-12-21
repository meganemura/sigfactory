# Following a zero-argument Action View tag call

## Hypothesis

The local Campfire 8a58768a run on 932834b8 mentions tag in
26 unresolved method result explanations. Four occur on a delegated
receiver. The other 22 are helper candidates, including calls with
blocks and void elements that this first experiment leaves open.
There is no coverage estimate for those candidates.

SIGFACTORY_VIEW_TAGS=1 tests a conditional contract in a booted app.
Require the synthetic builder outline and a checked source inventory
without tag_builder or TagBuilder references. Require the library
helper and its four optional parameters on every relevant view.
Withhold on a controller helper override, missing helper namespace
or conflicting helper definition. The no-argument overload returns
the builder. Legacy calls keep their existing fallback.

Only synthetic methods for a restricted list of ordinary elements
receive a blockless String result. The Action View implementation
wraps interpolated HTML with html_safe, whose ordinary SafeBuffer
is a String subclass. Calls with a block keep an untyped overload.
An inherited method such as object_id is not an HTML element.
Arbitrary delegate targets do not establish a view context.

## Limits and checks

The H_view_tags annotation is a hypothesis. The experiment lacks
a pinned implementation digest, proof of cache ownership, protection
against computed reflection, and proof of stable helper lookup after
boot. Keep it off. Ask Verify about the composed lookup and cached
builder premise. Ask Measure for independent runtime checks before
any promotion.

The Shop writer test exercises a synthetic helper and builder,
RBS parsing, a shadowed helper, an inherited name, missing source
evidence and the default-off path. It passed 14 assertions. Compare
the same body-enabled Campfire sample with the same lookup, relay
and controller switches. Count app declarations separately from
library helper and builder overloads.

## Anonymous block forwarding

On partial Campfire 8a58768a with bodies, lookup, relay and controller
contracts, 5c4ffa81 to 41c2588a gained four app returns and 27 typed
calls. Diagnostics grew from 114 to 121, all seven new warnings were
Ruby::BlockTypeMismatch. Error calls rose from 85 to 92 even though
error diagnostics stayed at 87. An anonymous forwarded block can be
absent. Requiring a block on the fallback overload rejects that case.

Keep the precise blockless overload first and allow an optional block
on the untyped fallback. With the emitted div overloads in an isolated
scarp fixture this reduced error calls from one to zero and increased
typed calls from two to three. Direct calls retained String, forwarded
and explicit blocks retained untyped. The writer test passed 16
assertions and focused Steep passed. Full paired recheck pending.

## Direct tag exits

On top of 89a6f345, SIGFACTORY_TAG_EXITS=1 with SIGFACTORY_VIEW_TAGS=1
tests a narrow scarp refinement. The optional forwarding overload
accepts both a Proc and nil. For an exact tag.element call with no
block, a content argument cannot change the String result under
H_view_tags. Check the generated annotated overload, the syntactic
receiver, unique source spans and the exact TagBuilder declaration.
Keep untyped on missing evidence, uncertain control flow, an untyped
branch, multiple definitions on a line, an explicit or forwarded
block, a splat or a conflicting declaration. Existing later result
checks still apply. No general change to chosen_by_untyped handling.

A scarp fixture gave a String result for direct untyped content,
kept a break block and anonymous forwarding untyped and refused an
unknown exit, another declaration and a missing marker. Six assertions
passed. The local Campfire hypothesis is up to three recovered returns.
No target gain claimed yet. Marker spelling alone does not prove
runtime dispatch or immutability. Keep this high-risk experiment off.

### Local result

On partial Campfire 8a58768a compare 89a6f345 with 234ecb63, enabling
only the additional direct exit rule over the same experimental stack.
Returns rose from 233 to 236 of 888. All three new results were String.
Parameters stayed at 24/484 and ivars at 26/151. Total coverage went
from 283 to 286 of 1,523 (18.58% to 18.78%). No prior type changed or
disappeared. Both runs had 3,364 typed and 85 error calls of 5,254
with the same 114 diagnostic positions, kinds and severities including
one interruption. Compared with 76cf4486 only the builder signature
file differed. The seven additional forwarding warnings did not recur.
This is not a default result.
