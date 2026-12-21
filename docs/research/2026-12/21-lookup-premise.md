# Joint sensitivity to unknown dispatch and prepend

Does a selector explain an unknown result on its own? In an earlier
Campfire replay, resolving one computed selector left all 837 affected
method decisions blocked by a second possible replacement. Measure
the joint effect before investing in individual dispatch rules.

## Screen

On b2ef4532 the library tree and target pins match 105f4f0d. For each
pinned application, parse app and lib Ruby files with Redefined.definitions.
Pass the same rows to Redefined.reasons_for with lookup false and true.
The latter experiment assumes that public_send with a computed name
and prepend of a module do not replace a method where both the affected
owner and the set of names are unknown. Retain explicit redefinitions,
other forms of metaprogramming and any evidence identifying a name or
an owner. Count distinct path and line keys, before matching methods
to generated signatures.

| Source | Definitions | Blocked | Under hypothesis |
|---|---:|---:|---:|
| Campfire 8a58768a | 869 | 869 | 2 |
| CodeTriage b1041cb9 | 318 | 0 | 0 |
| Lobsters 264d5897 | 778 | 0 | 0 |
| Writebook 45422f2d | 542 | 1 | 1 |

The 867 changed keys are an upper bound on newly considered locations
in that inventory. Several definitions can share a line. A checker
still needs to resolve the body, dependencies and any explicit exits.

## Experiment boundary

Run the installed gem twice on a pinned disposable copy, enabling
types_from_bodies in both settings and SIGFACTORY_LOOKUP_PREMISE=1
only in the experiment. The run records H_lookup when the premise
changes the refusal count. Inspect decisions and annotated method
results, then compare emitted signatures and unbaselined diagnostics.
Keep the experiment off by default. No result here establishes stable
lookup. A computed selector can invoke a method that replaces a body.
A prepend can put a module defining the same name ahead of the class.
Neither case is ruled out by a successful boot.

The next step is to derive a finite selector set and the effective
methods introduced by each module, with invalidation on replacement.
Retain both guards if either path lacks evidence.

## Frozen replay

At 6ead8fbb the partial Campfire 8a58768a replay reproduced both
signature trees byte for byte. With body inference on, the additional
lookup assumption changed returns from 30 to 169 of 888, parameters
from 12 to 18 of 484 and fields from 24 to 26 of 151. The combined
66 to 213 of 1523 is an experimental gain of 147. It cannot be added
to the separate yield experiment. Frozen stats recorded 3277 to 3321
typed calls of 5254 and 67 to 85 error calls. The unbaselined check
changed from 97 to 114 diagnostics with one interruption each. It added
18 NoMethod errors and removed one empty collection warning. No new
finding has been adjudicated. Keep this assumption disabled. No shipped
gain is claimed. Review the added findings before any narrower trial.
