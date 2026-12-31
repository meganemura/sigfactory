# Which block owns a read?

Two reads of `x` in sibling blocks can be equal as syntax but have different
parents. The Ruby test checks the parent table against child edges by object
identity. Rebuilding it with ordinary hash equality makes the first read
point into the second block. Even a table with strictly decreasing depths
can make that mistake.

In the model each key denotes one occurrence. An edge decision can inspect
both child and parent, with the original query fixed. An answer must skip
every intervening edge and either take the first match, stop at a barrier,
or reach a root. For example, an unrelated parameter permits continuing,
while reassignment of a shadowing parameter prevents fallback.

* `finishes` gives a completed answer with depth plus one steps, including
  a possible root check, assuming every parent has smaller natural depth.
* `stays_inside` preserves any set closed under the parent map. To exclude
  siblings use the starting occurrence and its actual ancestors as the set.
  This requires each table entry along that path to stay on it.

The proofs assume a fixed map and total decisions. They do not establish
those premises for arbitrary Ruby objects, shared subtrees or mutations.
The fixtures exercise the current parser and lookup methods separately.
No return type is generated here.

From the repository root run

```sh
(cd verification/lean && lean ../experiments/parent_lookup/Parent.lean)
bundle exec ruby verification/experiments/parent_lookup/project_test.rb
```
