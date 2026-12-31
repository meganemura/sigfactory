# Multiple assignment keeps its right-hand value

Ruby stores the string in `@fruit = (x, y = "pear")`. The translation
ends a sequence with a local target whose expression is nil. The Lean
reader check consequently reports only nil. A separate CLI run with
a synthetic gem gave an untyped reader. This is an internal discrepancy.

The model starts after any target address evaluation. Conversion and
writes can change state or fail. On success the result is the original
value. Erasing this phase requires successful conversion and unchanged
observable state. The theorem assumes this condition and does not prove
it for arbitrary Ruby. The replay checks identity and single evaluation
for 20 successes and checks ten exceptional paths across five target
forms. An array subclass bypasses its overridden conversion.

The trial uses only generated methods with dead local targets and
ordinary core classes. Arrays and the tested scalar literals require
no user conversion in these fixtures. It translates the right side once.
The other cases stop at an unknown conversion or a nonlocal target.
No assumption about later uses of reassigned locals is justified here.

| Reader checks | Covered | Missed | Unknown |
| --- | ---: | ---: | ---: |
| Stock literals | 8 | 32 | 10 |
| Trial literals | 50 | 0 | 0 |
| Stock boundary | 0 | 8 | 14 |
| Trial boundary | 0 | 0 | 22 |

Each of 36 examples runs with empty hypotheses and with the three
library hypotheses. Covered means the inferred set includes the runtime
tag. The custom object has no matching literal tag in this comparison.

The library scan counts 1,031 multiple assignments. Only 61 have one
of the four candidate right-side node classes. None of the 67 trailing
comma cases does. Of all assignments, 74 end a statement list, which
alone does not establish whether the result is used. These counts do
not predict a gain in verified signatures.

Run from the repository root

    (cd verification/lean && lean -E hasSorry ../experiments/array_coercion/Assignment.lean)
    bundle exec ruby verification/experiments/array_coercion/replay.rb
    bundle exec ruby verification/experiments/array_coercion/measure.rb
    bundle exec ruby verification/experiments/array_coercion/scan.rb

## Selection before assignment

The last theorem assumes an ordinary selection returns no row or an
input row. Under this premise, checking the empty result and all rows
suffices for a property of the result. Here the property of interest
is absence of a user conversion during flat destructuring. Effects of
the selector and block still need separate checks.

The replay enumerates 121 lists of zero to four array rows with flags
drawn from nil, false and true. After rejecting true flags, ordinary
keys and block-local next preserve the selected row or nil in all 242
runs. A break carrying a probe replaces the result and triggers to_ary
in 116 cases. The five empty selections never enter the block.
