# What an indexed ||= returns and stores

Consider a standard Ruby Hash with a constant default and a stable key.
A missing entry and an entry holding nil are distinct. For a missing
entry, lookup reads the default. A truthy read skips the right side and
the write. A falsey read writes the right side even if that value is
itself nil or false.

The Lean model describes successful evaluations with ordinary Hash
dispatch. It assumes the key and receiver stay stable, the lookup has
no effects and the right side, if evaluated, supplies a value without
interfering with the operation. The following claims concern that slot
immediately after evaluation.

* `missing` characterizes absence exactly. The key was missing and the
  default was truthy.
* `linked` shows the result is the stored value if the key was present
  or the default was falsey. This includes the ordinary empty hash.
* `typed` transfers a common predicate from possible truthy reads and
  the right side. Falsey old entries need no such guarantee.

Ruby checks 392 combinations of eight initial slot states, seven defaults
and seven right sides. It checks result identity, presence, stored identity
and right side evaluation count. Of these, 280 skip evaluation, 35 leave
the key absent and 32 write a falsey value. A shared default array can be
mutated without creating an entry. A separate counterexample outside the
model uses a default proc that stores one array and returns another.

The Prism scan on ddc4bde0d finds 738 indexed ||= sites in lib, all with
one argument node. Of these, 453 have a local receiver. In 299 cases a
preceding top-level statement of the enclosing method assigns an empty
hash to the same name. Of those, 106 have an array literal on the right.
This lexical filter does not resolve shadowing, reassignment, control
flow, later default changes or custom dispatch. Counts are candidates
for analysis and do not measure inferred types.

Run from the repository root.

```sh
(cd verification/lean && lean -E hasSorry ../experiments/hash_or_write/Slot.lean)
ruby verification/experiments/hash_or_write/replay.rb
bundle exec ruby verification/experiments/hash_or_write/measure.rb
```
