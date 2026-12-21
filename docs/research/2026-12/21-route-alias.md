# Request escape and route evidence

In the partial Campfire 8a58768a run, nine ivar decisions first lost
their input at params. Five included find. An array input can change
the finder result into an array, so using a scalar without evidence
would contaminate subsequent calls.

Instrument RouteReach.held during Reflect::RouteSegments.read under
the test environment, with the route code from 234ecb63. Count the
observed routes, direct dispatch flag, per-read refusal reasons and
final expansion rows. The baseline has 176 routes, no visible direct
dispatch, 60 refusals from a shared module storing the request, two
other refusals and zero expansion rows.

In a separate in-memory counterfactual only, remove the shared
module's write veto before running held. Keep the reads, hooks, route
coverage, wrapper checks and all other vetoes. Thirty reads then
qualify and 19 controller rows survive. These are potential route
facts and do not count as typed app declarations. No gem rule or
measurement input has been changed by this diagnostic.

A request stored on a CurrentAttributes class can escape through the
writer, delegated methods, the instance or the attribute store.
A later reader could replace a key with an array before a finder.
Absence of direct writes on the controller is insufficient. Verify
was asked about alias conditions on sigfactory-1552. Next measure the
downstream upper bound in isolation and determine whether evidence
can justify the assumption without suppressing real writes.

## Downstream upper bound

The isolated partial Campfire experiment with body inference enabled
and the shared write veto removed from the in-memory summary produced
19 controller rows and 28/151 typed app ivars versus 24/151 before.
Returns stayed 30/888 and parameters stayed 12/484. Total moved from
66 to 70 of 1523. Measure reproduced mutation through the stored request
before the first params read. Reject the relaxation. The four potential
ivars do not justify discarding alias evidence.
