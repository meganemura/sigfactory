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
