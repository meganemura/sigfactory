# Where a forwarded block exits a recursive search

A search yields the current node, then checks its children in order
with `any?` if the block gave a falsey value. Each recursive call
forwards the original block. For a block supplied directly to the
outer call, these two ways of leaving it have different effects.

* `next false` lets the search visit children or siblings.
* `break false` ends the outer call, even several levels down.
  The same applies to `break nil` and `break :token`. The value
  escapes without conversion to a Boolean.

## What the model establishes

Each occurrence in a finite forest has a potential block outcome.
The model assumes a fixed child order, ordinary Array predicate
dispatch and a live outer call targeted by every escape. Normal
outcomes record truthiness. Escape outcomes also distinguish the two
Booleans, nil and a representative other value. Exceptions, further
nonlocal transfers and changes to the tree are outside the model.

`flatten` proves that recursive search with an arbitrary pending tail
agrees with the flat predicate fold over preorder followed by that
tail, both in result and in number of visits. The pending tail is
what the caller would search on a miss. The proof uses
[the array predicate model](../array_predicates/Fold.lean).

By `exact_boolean`, the result is Boolean exactly when every break
reachable after only falsey ordinary results carries a Boolean.
An earlier truthy result makes a later break irrelevant. This condition
concerns the caller's block as well as the method body.

## Reproduce

From the repository root with the pinned Lean toolchain installed run

```sh
bundle exec ruby verification/experiments/forwarded_search/search_test.rb
```

The test compiles the fold in a temporary directory and checks the
proofs. It compares Lean with `Sigfactory::Reading::Sources.any?`
on the five Prism nodes of `1; 1; 1`. Each node has four ordinary
outcomes and four breaks. The 32,768 plans run twice, with implicit
block results and with explicit `next`. The test compares the returned
object and the exact prefix of node identities, so the three equal
integer literals remain distinguishable.
