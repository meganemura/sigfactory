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
