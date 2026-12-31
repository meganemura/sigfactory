# Grouping values with conditional hash writes

Start with an ordinary empty hash. A step selects a key, obtains its
array with `groups[key] ||= []` and appends zero or more elements.
A singleton batch models << and a longer batch models concat. An empty
batch also models just ensuring the entry exists. Empty arrays are
truthy in Ruby.

The Lean model uses an optional list for each key. For any finite trace,
`contents` gives the initial contents followed by all matching batches in
order. The separate `absent` theorem characterizes missing keys even when
every matching batch is empty. Starting from an empty table, `elements`
transfers a common predicate on batch elements to every observed element.

The model assumes stable key equality matching the hash, standard
operations, fresh arrays per new key and no interference with the table
or its arrays. Batch values must already satisfy the desired predicate.
A heap-dependent predicate also needs separate preservation evidence.
Only completed steps on paths returning the table are represented.

The Ruby replay checks 32,768 five-step plans against selection by key.
It counts 4,202 present but empty groups across all plans. Two negative
controls use a shared truthy default and an explicitly shared array.

The theorem `group_type` also transfers a key predicate and an element
predicate indexed by key, including a key witness for an empty group.
This requires the modeled equality to agree with the hash. A further
1,024 plans use fresh array keys with a numeric component. Ruby groups
the integer 1 separately from the float 1.0 under eql?, even though
they compare equal with ==. One group accepts strings and the other
accepts integers. An identity hash provides a negative control for
combining distinct arrays with equal contents.

The theorem `projected` starts from typed input rows. A guard may skip
a row or emit a key and one element. The caller must show that the
projection respects both predicates on accepted rows. Ruby block argument
binding and the types of any field readers are separate obligations.

## Candidate scan

On ddc4bde0d, Prism finds 299 indexed conditional writes after a
top-level empty hash assignment to the same local name. Requiring one
local write and excluding possible shadowing, nested scopes and selected
frame operations leaves 241 sites. Restricting reads to the indexed
receivers and a possible final read leaves 72. Requiring that final read
and only empty array initializers leaves 16 sites in 11 method and name
pairs. Eight sites use an array literal as a key. Eleven sites have an enclosing << call, three have concat and two
have neither. Nine pairs have no explicit return in the scanned body.

These filters use syntax only. They do not prove dispatch, prevent
indirect mutation, resolve every binding or cover early exits. Candidate
counts do not measure new signatures.

Run from the repository root.

```sh
(cd verification/lean && lean -E hasSorry ../experiments/hash_groups/Groups.lean)
ruby verification/experiments/hash_groups/replay.rb
bundle exec ruby verification/experiments/hash_groups/measure.rb
```
