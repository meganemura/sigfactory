# What survives a container return?

Containers.lean imports DeriveRbs. For the current conversion of a
list of tags, even one named member makes the entire union unresolved.
The emitter therefore returns none. This applies to the named tags
array and hash and to a union of array with nil. The rule tests whether
a type is named, without inspecting the contents of a container.

## Same plan, different value

The replay compares complete result plans before adding batch IDs.
It uses five pairs under both empty hypotheses and the three library
hypotheses. The paired methods have the same name and parameters.
They differ in the order or reuse of parameters, a symbol key, the
assignment of values to keys, or the repetition of a dynamic key.
All ten plan pairs agree. The checker reports the expected outer tag.
Each pair runs with twelve ordered pairs of values of distinct classes.
All 120 comparisons differ in the sequence of element classes or the
mapping from keys to value classes. A repeated key can even change the
size of the hash. A separate splat control produces a different plan
with an unknown result under both sets of hypotheses.

The second theorem states the information limit. A deterministic
decoder of one observation cannot be exact for two different shapes.
This permits a common approximation. Recovering the precise examples
requires additional evidence such as operand identity, literal keys
and the rule for overwriting equal keys. Later mutation is a separate
obligation.

## Library inventory

At 07a9864e1, translate each library file separately under the three
library hypotheses. In a separate conditional cohort, take files whose
only havoc reason is core_meta:method and treat zero-argument calls
named method without a block as ordinary external calls. This trial
does not establish the external frame condition.

| Cohort | Files | Queries | Typed | Array | Hash | Array or nil |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ordinary | 307 | 2543 | 23 | 9 | 2 | 0 |
| Conditional | 32 | 636 | 13 | 3 | 0 | 1 |

For each container result the script matches the class path and method
to a single source definition. Nine array results end in direct array
literals and three in choices between array literals. One choice has
equal lengths on both sides. The other two include an empty array.
Both hashes have explicit symbol keys. The nullable result reads a
field. These are descriptions of the final expressions, without a
proof of the contents or a count of new product signatures.

Run from the repository root

    bash verification/experiments/container_results/check.sh
    bundle exec ruby verification/experiments/container_results/replay.rb
    bundle exec ruby verification/experiments/container_results/measure.rb
