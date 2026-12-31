# Locals across short-circuit assignments

Inside an evaluated right-hand side, a direct local assignment followed by
a read gives the assigned value. After the conditional assignment, the
local keeps its prior value on a skipped path. A fresh method invocation
starts that local at nil even if the receiver has retained the slot.
For example, calling Cache#fresh twice on the same initially empty cache
returns "pear" and then nil. Reading the slot instead would give "pear"
both times.

Skipped.lean models normal completion with one local assignment, no
intervening writes and no conversions. The outside theorem characterizes
a predicate valid for either guard outcome when both are possible. If the
guard is known, only the corresponding path matters. The repeat theorem
specializes to a guard that closes after the first write.

Run from the repository root:

    (cd verification/lean && lean -E hasSorry ../experiments/skipped_locals/Skipped.lean)
    bundle exec ruby verification/experiments/skipped_locals/replay.rb

The replay varies a seed and two pairs of right-hand and prior values
over five Ruby values, giving 3,125 two-call traces per operator.
Of 6,250 calls each, ||= skips 4,500 and &&= skips 3,250. The observed local
differs from the proposed right-hand value 3,600 and 2,600 times respectively.
These counts measure value differences in the model, not type errors.
