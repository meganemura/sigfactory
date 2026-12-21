# A return type for the last override in an observed class hierarchy

## Motivation

In the local 5c4ffa81 Campfire 8a58768a sample, 14 return decisions
mention family disagreement. Nine of these had previously named
head or redirect_to. Among all 14, seven have one direct superclass
in their family and no known subclass. Two of those seven have a
parent method defined inside a block and are excluded. The remaining
five are candidates, subject to the body and lookup checks.

## Experimental rule

SIGFACTORY_LEAF_RESULTS=1 requires an app boot. Use the existing
class hierarchy to find classes with no observed descendants. Check
that the observed superclass is the direct parent in the facts.
For a non-singleton method with just that parent in its override
family, require reciprocal membership and a single observed body on
each side. Exclude a parent definition inside a block, declarations,
overloads and library bounds. Only keep an already supported body
type on the concrete child. The original agreement check still runs
for the parent, so a caller using the parent type cannot acquire the
child's narrower answer from this step. No new union is constructed.
Mark inferred returns in the experiment with the run-wide H_leaf
assumption, including unrelated results.

A later subclass, an omitted target, or an overriding prepended
module can invalidate the argument. Verify should check that a
complete descendant relation and stable lookup suffice for this
direction of propagation. Retain the default-off switch while the
independent check is pending.

Three focused tests passed with 17 assertions, including differing
body types, unknown parent or child, missing evidence, a blocked
parent, a library contract, extra family members and the default
path. The local experiment should compare the same application with
the view tag, controller, lookup and relay options fixed. No gain is
claimed from the candidate census.

## Local result

On partial Campfire 8a58768a, compare 41c2588a to 76cf4486 with
body inference and the same experimental stack above. App and lib
returns rose from 231 to 236 of 888. Two results were true or nil,
two Integer and one true. No existing result changed or disappeared.
Parameters stayed at 24/484 and ivars at 26/151, taking the total
from 281 to 286 of 1,523. Both runs had 3,357 typed calls of 5,254,
92 error calls and the same 121 diagnostics including one interruption.
The existing tag forwarding warnings require a separate fix. These
five slots depend on experimental family closure and lookup premises.
They do not establish a default gain or proof.
