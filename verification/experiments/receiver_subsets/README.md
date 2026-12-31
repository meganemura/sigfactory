# How many calls must a receiver assumption cover?

A fixed order can credit a gain to whichever group comes last. Instead,
compare all 16 subsets of four groups of zero-argument, block-free
calls named method. Each selected call is eligible for ordinary external
translation under the three library hypotheses. This is a sensitivity
measurement. A syntactic binding does not guarantee safe dispatch.

The mask adds 1 for other receivers, 2 for single named block parameters,
4 for a sole numbered parameter and 8 for required block parameters
alongside other parameters. The visitor follows lexical depth. Other
includes calls with no explicit receiver and unrecognized bindings.
The syntax count includes unvisited parts of interpolated strings.
Removed counts the net reduction in havoc sites.

At 07a9864e1 the population is 32 individually translated library files
whose only original havoc reason is core_meta:method. Each mask yields
636 checker results. Typed counts non-null type sets.

| Mask | Syntax | Removed | Typed |
| ---: | ---: | ---: | ---: |
| 0 | 0 | 0 | 0 |
| 1 | 62 | 50 | 4 |
| 2 | 42 | 39 | 2 |
| 3 | 104 | 89 | 8 |
| 4 | 25 | 24 | 2 |
| 5 | 87 | 74 | 6 |
| 6 | 67 | 63 | 4 |
| 7 | 129 | 113 | 13 |

Adding 8 to any mask above adds four syntax sites and removes three
more havoc sites without changing the typed count. The script reuses a
plan only when the file and selected offsets are identical.

## Joint gains and retrospective selection

Every nonempty prediction list for a file matches its full-mask list,
including class, method and type set. For each productive file the
script intersects all successful masks and checks that a mask succeeds
exactly when it contains this intersection. These are observations about
this snapshot, not assumed properties of the checker.

| Minimum mask | Typed results |
| ---: | ---: |
| 1 | 4 |
| 2 | 2 |
| 4 | 2 |
| 3 | 2 |
| 7 | 3 |

Five results need more than one group. Applying one mask across all
files requires 129 syntax sites for all 13 results. Choosing a mask per
file after seeing outcomes needs only 59. The latter is an optimistic
lower bound within this menu. It is not a policy for unseen files or
evidence of runtime correctness. The count treats every syntax site as
one unit and does not estimate human review time.

Lean proves that covering a required group cannot cost less than
selecting just that group and that full gain requires every productive
file when gains are positive and additive. The Ruby script enumerates
the 4,096 subsets of 12 productive files using their minimum masks.
For exactly 5, 8, 10 and 13 typed results the minimum syntax counts
are 8, 25, 38 and 59 respectively. The script stops above 16 productive
files to bound this enumeration.

Run from the repository root

    (cd verification/lean && lean -E hasSorry ../experiments/receiver_subsets/Minimum.lean)
    bundle exec ruby verification/experiments/receiver_subsets/bindings.rb
    bundle exec ruby verification/experiments/receiver_subsets/measure.rb
