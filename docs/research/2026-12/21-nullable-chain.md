# Typed calls downstream of one nullable reader

Campfire 8a58768a, frozen research signatures from 4469f1a4 with
joint propagation and join tail. This is a one-pass Scarp 0.3.3
counterfactual. It does not rerun inference or establish a gem KPI.

Copy app, lib, Steepfile and sig into a disposable directory. Run
`scarp check --jobs=1 --format=json --calls --results --output=out.json`
with the following independent perturbations to the copy.

| Arm | Current.user result | NilClass#rooms | Concrete calls |
| --- | --- | --- | ---: |
| A | untyped | absent | 1515 |
| B | untyped | () -> bot | 1515 |
| C | User or nil | absent | 1571 |
| D | User or nil | () -> bot | 1597 |

The denominator is 5254 Ruby call keys by path, start and end
coordinates and selector. Count unique typed records with a nonempty
result containing no untyped and different from bot. Reject records
marked chosen_by_untyped or untyped_branch. No previously counted
call lost or changed its type in A to B, A to C, A to D or C to D.

C turns twelve untyped rooms calls into no_method. Only D recovers
all twelve and fourteen downstream calls, including four find_by
calls. This gives a reason to investigate the pair even if action
return types carry little value.

Never ship the synthetic NilClass declaration. It can hide a real
diagnostic and asserts a method exists. A normal-exit inference rule
must preserve the nullable receiver warning, exclude safe navigation
and account for rescue paths. Require stable non-nil dispatch, no
responding nil method, refinement or method_missing fallback, and
independent evidence of the reader contract. An unchecked writer
or a nil implementation returning a value invalidates the experiment.

## Replaying the original nullable report

Run ruby verification/inference/nullable_replay.rb ROOT C.json rooms
with C's signature directory and original report. The report is parsed
frozen. No signature on NilClass is used. The last argument is an
explicit research premise that nil cannot normally return from that
selector. Supply no premise to the projection and it returns no result.

Restrict the body to a single chain of ordinary no-argument calls on
a constant reader. Require unique call spans, a nullable reader result,
a matching no_method and direct declarations admitting zero arguments.
Stop before a second nullable receiver. Keep a final nullable result.
The output is separate from the original diagnostics and signatures.

On C the replay projects five helper results. Four room_scope bodies
give a collection proxy or association relation. One default_room gives
Room or nil. All five match the D checker experiment. These results
are conditional on the supplied nil failure, effective dispatch, exact
reader contract and matched source and checker inputs. The declaration
index alone cannot prove these or rule out overrides. The five are
not additional typed calls or shipped gains. Run the sibling
nullable_chain_test.rb for five tests and 18 assertions.

## Callers of the conditional results

Arm E starts from C, with no NilClass overlay. In a disposable copy
of generated RBS, replace only the five private untyped helper results
from the replay. The four overrides must agree (Results family rule).
Give all four the union of their two observed result classes, the
association relation and the collection proxy. Keep the fifth result
nullable. No parameter, block, or source text changes. Run the same
Scarp command again.

Concrete calls rise from 1571 to 1574 of 5254, with no existing concrete
call lost or changed. The gains are two calls to the helpers and one
subsequent find_by. All 195 diagnostics match by file, code, start
position and header, including the missing-method warnings. This
isolates the effect of the five signatures on callers. It does not
show that normal gem rounds derive those signatures, that every
override was observed, or that the nil failure assumption holds.
