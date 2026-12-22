# Bounding replacement effects before body inference

One computed dispatch can suppress unrelated method bodies throughout a
project. Can we still recover decisions if we require independent evidence
for each direct call to the forwarding method?

Base 042ead996190ac89c3c22d1e663a320352de5f42. Extract only the replacement
analysis from the earlier 20ca84fc experiment. Leave constructor, writer,
contract and joint propagation experiments out. Run the lookup premise only
on booted applications with body inference and SIGFACTORY_LOOKUP_PREMISE=1.
Mark the whole run H_lookup if the set of held definitions shrinks. No
default change or verification credit.

## Evidence and limits

* A singleton wrapper forwards a required positional selector exactly once.
  Reject writes, captures, reflective access and indirect entry paths caught
  by the syntax screen. Require literal first or last at all direct calls.
* In the stricter arm, use calls checked against the initial skeleton before
  inferring any bodies. Match unique source lines, receiver types and exact
  singleton declarations. Another class calling its own same-named method
  cannot supply the missing evidence. Missing calls and ambiguous lines fail
  closed. This deliberately does not bootstrap evidence from later rounds.
* For a top-level prepend with a simple module constant, intersect the source
  inventory with the boot inventory by requiring identical instance method
  names, including private ones. Keep those names blocked. Reject open
  ancestors and visible hook overrides. A splatted attribute list remains
  a replacement candidate even when its boot inventory clears the hook check.

The checker witnesses only direct callers. External clients, hidden callbacks,
constant rebinding, later module changes, and the effective implementations
of public_send, first and last remain assumptions. Neither literal selectors
nor a successful type check prove absence of side effects. Verify would need
caller completeness and dispatch stability before promotion.

## Local reproduction

Use separate clean copies of Campfire 8a58768a with identical app, lib,
configuration, Steepfile and saved boot facts (digest prefix f208b8b6).
Under Scarp with types_from_bodies true, load Facts and use CLI read_as,
declarations, outlines and write_signatures in order. Compare the switch
unset or 0 with 1. Then run
`bundle exec scarp check --format=json --calls --results --jobs=1 --output=check.json`
in each copy. Count decisions with a type separately for methods, variables
and parameters. Compare Ruby call rows and diagnostics separately. This
replay bypasses fresh Rails boot and cannot establish ordinary init coverage.

## Witness hardening

The first checker arm at 1d98f8fc also allowed an empty argument vector in
a synthetic typed checker record. Require the exact positional count and a
symbol node in the forwarded position, and make observed calls a required
input. Missing arguments and non-symbol checker records now keep the hold.
Focused test lookup_premise_test.rb passes 9 tests and 79 assertions.
Scarp and Steep accept the changed module.

## Tracing the next dependency

The switch-off control settled in three rounds with 3/946 methods, 30/252
variables and 12/255 parameters decided. Standalone Scarp saw 5,254 calls
in 190 Ruby files, 3,247 typed calls and 1,240 typed calls with a reported
return type containing no untyped. The control had 143 diagnostics before
classification. These local counts are not Targets KPIs.

Standalone Scarp reports a relation union for two of the five wrapper
inputs. Replaying CLI read_as, declarations, outlines, implementing with
Signatures.known, unsaved_code and answering_results.calls against the
settled signatures gives three. The two class_methods bodies already have
singleton self annotations inside generation. Do not add a second self rule.
One scope input loses its type at the unknown-input overload screen. Both
where and reorder see unknown arguments. A further input starts with an
unknown receiver. The public singleton wrapper is itself outside ordinary
parameter inference. A receiver-preserving contract alone cannot resolve
all three constraints. Keep the overload screen until equivalent results
across viable declarations and downstream eligibility can be established.

## Syntax-only comparison

The syntax comparator ce1807b1da8dd2ae1545c55bd0a6ce95594eea19
settled in six rounds. All previously typed decision records survived.
These are local body decisions under an explicit hypothesis.

| Metric | Control | Syntax | Delta |
| --- | ---: | ---: | ---: |
| Methods / 946 | 3 | 144 | +141 |
| Variables / 252 | 30 | 32 | +2 |
| Parameters / 255 | 12 | 17 | +5 |
| Total / 1,453 | 45 | 193 | +148 |
| Typed calls / 5,254 | 3,247 | 3,288 | +41 |
| Typed with no untyped in result / 5,254 | 1,240 | 1,374 | +134 |
| Diagnostics | 143 | 161 | +18 |

Normalize generated T(n) identifiers before diffing Ruby diagnostics.
All additions are NoMethod diagnostics involving nullable unions. None
disappeared. Classification needs independent review. The two extra
variable decisions are optional and the parameter gains are four HTTP
responses and one string. The experiment remains disabled.

## Final replay and diagnostic attribution

Both 1d98f8fc and 9d943e27 settled in six rounds. Comparing each entire
generated sig directory with ce1807b1 found no byte differences. Both
reproduced the syntax column above, including the same diagnostic counts.
This preserves the measured gain under the stricter evidence requirements.
It does not establish completeness of the caller set.

I traced the 18 additional receiver diagnostics in the local comparison.
Fourteen depend on optional results from first, including three reads via
two controller variables. Empty relations remain possible. Four involve a
repeated call to a conditional parser with a nil rescue path. Checking its
first result cannot establish the next result without evidence that the
receiver, inputs and dispatch remain stable. Keep both sources nullable.
There is no false-finding count pending independent classification. The
default delta remains zero.

## Deferred constant resolution

A hook may run after a constant has been rebound. A synthetic owner initially
held a module defining hidden. Removing the constant and installing a module
defining unrelated made the deferred prepend change unrelated from 2 to 3.
The earlier screen accepted direct assignment, qualified assignment, multiple
assignment and reflective replacement against the old inventory.

Reuse Redefined.assigned_constants and reject a matching final component.
Reject reflective constant setters and references to them conservatively
even if a particular setter could be unrelated. An unrelated ordinary
assignment remains eligible. External replacement is still an assumption.

The focused suite now has 10 tests and 88 assertions. With 190 source files
and 5,233 calls converted by ScarpProject.calls_from from the control JSON,
both screens returned identical definition rows. Redefined.reasons_for
held 869 keys originally and 8 under either screen. This isolated replay
does not rerun settlement or establish a new coverage number.

## Matching the wrapper at boot

A singleton declaration with the same name and arity can still move the
selector. For example, swapping the second and third parameters changes
which actual argument is dispatched. Require exactly one public singleton
definition on the reflected owner with the same required parameters in
order. Decline owners with extensions, gem methods, a competing generated
singleton method, an assigned path component or reflective constant setters.

The focused suite passes 11 tests and 98 assertions. Scarp and Steep accept
the changed module. The isolated Campfire replay against c15aa447 preserved
all narrowed rows and all eight remaining holds. Matching metadata does not
prove body identity or caller completeness. No default change.
