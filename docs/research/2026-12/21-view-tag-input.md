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

## Local replay

The 932834b8 control and 5c4ffa81 controller run have the same
3330/5254 typed calls, 85 error calls and 114 diagnostics, including
one interruption. The only message change is the checker's internal
type variable number. The 52 additional typed returns on the controller
branch did not introduce new diagnostic locations.

Compare 41c2588a with 5c4ffa81 on the same boot and settings as the
controller replay. The newer branch also carries the contract premise
annotation follow-up. Both runs converged in seven rounds. Four
previously untyped helper returns became String. No earlier method,
parameter or variable decision lost its type or changed value.

Of 26 prior tag explanations, four remain on the delegated receiver.
The next explanation now names div five times, button twice, a custom
element twice, image_tag twice, and link, meta, time, concat, menu and
input once each. One other case has no single named result blocker.
Do not generalize from blockless elements to arbitrary block control
flow. Investigate void elements and the library's exact signatures
separately. No application gain is expected from counting builder
overloads themselves.

The generated declaration measurement gives 227 to 231 of 888
returns, unchanged 24/484 parameters and 26/151 instance variables,
and 277 to 281 of 1523 total (18.19% to 18.45%). Frozen call and
diagnostic comparison for the view experiment remains pending.
