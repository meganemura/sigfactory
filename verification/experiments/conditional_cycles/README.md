# Two slots with a conditional copy

Start with slots (a, b). One call assigns right to left when a guard on
left allows it. The other always assigns left to right. Either order and
arbitrary repetition are allowed. A successful copy makes both slots equal,
so every subsequent call preserves the pair. A skipped copy leaves it intact.

Cycles.lean proves the exact reachable states and return sets. Each method
can return a, and can also return b if the guard allows the initial copy.
The right slot itself can still contain b before any calls, even when the
guard is closed. For example, starting at (0, nil) with ||=, neither method
can return nil. Ruby treats zero as truthy.

This assumes one receiver, direct copies, a stable guard and no other
writes. A conversion on the right can introduce a third value, as the
negative control demonstrates. Matching slot names across owners cannot
establish the receiver premise.

Run from the repository root:

    (cd verification/lean && lean -E hasSorry ../experiments/conditional_cycles/Cycles.lean)
    bundle exec ruby verification/experiments/conditional_cycles/replay.rb

The replay explores both calls from each distinct pair for 25 seed pairs
per operator. It checks 55 states for ||=, 61 for &&= and 69 for direct
assignment, with 370 calls overall. These are synthetic cases, with no
estimate of prevalence or inference coverage.
