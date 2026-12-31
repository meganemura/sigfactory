# When an append returns the accumulator

Ruby's ordinary Array#<< returns its receiver. A block ending in an
append can pass that receiver to a caller that stores the block result.
A later append whose result is discarded does not revoke the reference.

Escape.lean models one initially fresh accumulator and one optional
reference retained by an observer. A push can publish its result, a
write through the observer takes effect only when it holds a reference,
and forgetting drops that reference. For a fixed predicate on immutable
values, exact_check proves that every final element satisfies it exactly
when the starting elements and all effective writes satisfy it. The
second theorem exhibits a delayed violation. This is an append-only
trace model. It assumes ordinary dispatch and a faithful event trace.
It does not infer aliasing, model destructive updates to elements or
prove anything about writes after the trace.

## Replay

Run from the repository root.

    (cd verification/lean && lean -E hasSorry ../experiments/append_escape/Escape.lean)
    bundle exec ruby verification/experiments/append_escape/replay.rb
    bundle exec ruby verification/experiments/append_escape/scan.rb

The replay uses a fresh shop for each length-five trace over five events.
The integer predicate holds in 2,446 traces and fails in 679. Testing
only an immediately adjacent publication and symbol write misses 194
violations. Tracking the retained reference agrees in all 3,125 cases.
A separate control demonstrates a second alias outside the model.

## Source inventory

At 07a9864e1, 698 methods in 383 library files end with a local read.
The scan looks for a direct assignment of an empty array to that name.
It excludes other apparent bindings, selected control transfers and
dynamic calls. Of 108 remaining methods, 89 use every other read of
that name as the receiver of a single-argument append (127 sites).

* 32 discard all append results in a nonfinal statement.
* 29 have at least one potential block result and no unclassified uses.
* 28 have at least one other use or unhandled parent expression.

The scan follows statement lists, parentheses and conditional arms.
It classifies other contexts conservatively. It matches local names
syntactically and does not establish scope identity, successful dispatch,
element types or absence of other references. A block result can be
ignored by its caller. No count represents new signatures.
