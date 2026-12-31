# Which values reach a trailing comma?

A flat multiple assignment can run user code through implicit array
conversion. The experiment isolates the additional assumptions needed
when the right side is a method call, a guarded local or a cached value.

## Model and replay

In the Lean model, an optional row is either absent or an array.
Continuing past a truth test removes absence only under that premise.
The cache theorem applies to arbitrarily many normal steps starting
from an optional row. Each miss must produce an array. A hit makes no
demand on the skipped producer. The model assumes no other writes
between steps and treats a row as a value requiring no user conversion.
It does not model exceptions, aliasing or the Ruby interpreter.

The Ruby replay includes nil, false, an array and an object with a
conversion hook. In eight guarded runs two stop, five select an array
and one truthy object triggers conversion. Across 256 three-step
cache traces, 56 of 224 misses and 272 of 544 hits trigger conversion.
These deliberately include invalid starting states and producers.
The replay checks the returned first element, cache identity, producer
calls and conversion count independently at every step.

## Source observations

At f3593bf24, the syntax audit finds array tails and array-valued
explicit returns for the four direct producers. The two guarded reads
immediately follow assignments with an early exit on falsy values.
The producer ends in an array and has two explicit nil returns.
The captured cache starts at nil. On a miss the apparent call chain
runs through guard_notes, Guards.notes and Walk#notes. The first two
have early array returns and the third ends in an array.

This inventory skips nested definitions and lambdas. It cannot
establish target identity, all nonlocal exits, stability of captured
locals or absence of alternate writes. An annotation alone does not
discharge those obligations.

## Conditional measurement

Translate the CLI file alone under the three library hypotheses.
At selected local-only assignments, retain the translated right side
and assume that implicit conversion adds no effects. Each stage adds
sites to the preceding stage. The trial uses the existing abstraction
of local reads and does not infer types for destructured elements.

| Additional assumptions | Sites added | Havoc sites | Typed results out of 149 |
| --- | ---: | ---: | ---: |
| None | 0 | 11 | 0 |
| Direct producers | 8 | 3 | 0 |
| Guarded locals | 2 | 1 | 0 |
| Captured cache | 1 | 0 | 8 |

In a separate translation of all 382 library files with the CLI first,
applying all eleven assumptions to that file alone reduces havoc sites
from 515 to 504. Other files retain their original treatment.

The last column counts non-null type sets in the internal checker.
The measurement checks all eight predictions against 19 synthetic
invocations of the original CLI methods. The harness uses an allocated
CLI with in-memory output and workspace, empty diagnostics, and simple
project, row and claim doubles. It exercises only the non-Rails branches
of allow. The baseline stays in memory. Each observed return class must
match the expected class and belong to its inferred type set. These
samples do not prove coverage of all inputs or measure shipped signatures.

Run from the repository root

    (cd verification/lean && lean -E hasSorry ../experiments/tuple_paths/Paths.lean)
    bundle exec ruby verification/experiments/tuple_paths/replay.rb
    bundle exec ruby verification/experiments/tuple_paths/exits.rb
    bundle exec ruby verification/experiments/tuple_paths/measure.rb
