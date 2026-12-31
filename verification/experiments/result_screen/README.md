# Screening return queries before checking

A method can have a typed return only if the body chosen by the checker
ends in a supported expression. Screen.lean imports CoreRuby and proves
this implication for inferResultType with any literal oracle. It also
proves the corresponding expression lemma for every fuel value. Neither
lemma claims that passing the screen produces a type.

For a sequence, inspect its last expression. For a branch, require both
arms. Accept literals recognized by the oracle, instance variable reads
and implicit receiver calls without arguments or a block. The Ruby
screen follows the checker's JSON convention for empty sequences (nil)
and unknown literals. It keeps a query when any body matching the
canonical class and method passes. The checker still determines whether
that body is unique, reachable and safe. The proof covers the Lean rule.
The JSON mapping and Ruby implementation are tested separately.

## Measurement at 07a9864e1

Translate library files separately with the three library hypotheses.
The ordinary cohort consists of 307 files without havoc. The conditional
cohort consists of 32 files blocked only by core_meta:method. In that
cohort alone, treat zero-argument block-free calls named method as
ordinary external calls while building the plan. That additional frame
assumption is unverified. Files with no queries do not count in the
file columns below.

| Selection | Ordinary files | Queries | Typed | Conditional files | Queries | Typed |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| All | 153 | 2543 | 23 | 27 | 636 | 13 |
| Coarse | 99 | 1732 | 23 | 22 | 610 | 13 |
| File | 25 | 615 | 23 | 13 | 435 | 13 |
| Tail | 25 | 32 | 23 | 13 | 15 | 13 |
| Same | 25 | 32 | 23 | 13 | 15 | 13 |

Coarse requires a queried method marked exact by the translator and
some viable class body in the file, possibly a synthetic body. File
requires a viable queried body instead. Tail keeps only queries with a
viable body. Same additionally requires the translator's exact mark on
that query. The mark adds no selectivity in these samples.

The measurement reruns Lean with only the Tail queries, then restores
omitted rows as unknown in the original order. It checks equality of
all rows, including the provenance fields and the digest added by the
Ruby wrapper. Unknown rows use the current null-result format in this
comparison only. No narrowed output is published. Every non-null type
set survived. The template for each program stays intact,
including definitions needed for nested calls. Query counts do not
measure elapsed time or changes to shipped signatures. The screen is
specific to the current inference rule and must be revisited if that
rule learns new expression forms.

Run from the repository root

    bash verification/experiments/result_screen/check.sh
    bundle exec ruby verification/experiments/result_screen/examples.rb
    bundle exec ruby verification/experiments/result_screen/measure.rb
