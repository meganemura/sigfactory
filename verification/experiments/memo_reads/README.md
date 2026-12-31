# When do consecutive memo reads agree?

A method evaluates an instance variable ||= expression and may apply a
fixed observation to the resulting state. The observation can return the
slot itself, test for nil, or compute a label. Two consecutive calls have
no intervening action. Both evaluations complete. State includes the slot
and everything else used by the fallback. The observation has no effects.

In Lean, `repeat_iff` isolates the only case needing a second evaluation
of the fallback. Both the starting slot and the first result must be
falsey. In that case, the observation must agree across the two fallback
evaluations. Ruby false is non-nil but still triggers another evaluation.
The theorem `copy_stable` covers copying another unchanged slot, including
nil and false. The theorem `cached` covers a fallback guaranteed to fill
the slot with a truthy value. Agreement does not imply freedom from writes.

The Ruby replay enumerates all functions from five slot values to the
same five values and all starting slots. In 15,625 cases, 1,000 change
result identity, 625 change nil status and 750 change truthiness. All 25
constant fallback cases agree. The replay also checks a separate stateful
fallback that returns nil then a string, and a slot-dependent fallback
that returns false then nil. A suffix can turn either pattern into a
non-nil first result followed by nil.

Prism finds 224 instance variable ||= sites in lib on a4aaf949b. Of these,
89 are direct method statements, 78 are final and 73 are the sole
statement. Across all sites, 168 right sides contain a call, 89 contain
an instance variable read and one is a direct instance variable read.
No explicit read of the same slot was found. These overlapping syntax
counts include nested expressions. They do not detect indirect reads,
check dispatch or count annotations.

Run from the repository root.

```sh
(cd verification/lean && lean -E hasSorry ../experiments/memo_reads/Memo.lean)
ruby verification/experiments/memo_reads/replay.rb
bundle exec ruby verification/experiments/memo_reads/measure.rb
```
