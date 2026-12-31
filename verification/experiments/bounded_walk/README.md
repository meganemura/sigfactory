# Bounding an array traversal that appends children

A pending queue can grow after a visit. Count the sizes of its pending
subtrees instead. Each occurrence contributes its own weight, including
repeated references. Visiting a node removes its weight and adds only the
weights of the children selected for traversal.

## Scope

`Bounded.lean` imports the growing predicate model. Each step supplies
a block outcome and a finite list to append. The step itself must finish.
If the total weight appended at each step is strictly below the weight
removed, `pending_drop` proves that the whole queue loses weight.
`finite_visit` constructs a finite run by recursion on this sum.
`visit_bound` bounds the length of every run by the initial sum, including
short circuits and breaks.

For a finite tree the size of a subtree is one plus the sum of its child
sizes. `pruned_decrease` proves the required strict inequality when the
selected children form a subsequence of those children. Adding newly
parsed trees or duplicating children requires a separate argument.
These theorems assume the queue operations in the model. They do not
establish the behavior of arbitrary Ruby callbacks or method lookup.

## Check from the repository root

```sh
bundle exec ruby verification/experiments/bounded_walk/measure.rb
cd verification/lean
export LEAN_PATH=$(mktemp -d)
lean -E hasSorry --root=../experiments/array_predicates -o "$LEAN_PATH/Fold.olean" ../experiments/array_predicates/Fold.lean
lean -E hasSorry --root=../experiments/growing_predicates -o "$LEAN_PATH/Growing.olean" ../experiments/growing_predicates/Growing.lean
lean -E hasSorry ../experiments/bounded_walk/Bounded.lean
```

The Ruby check parses each library file with Prism and computes sizes
bottom up. For each predicate the block continues until the queue empties
or the selected stop condition holds. The check compares the running
weight with the unvisited suffix at exit and checks the bound on every
visit. These counts vary with the library. A run over 382 files gave the
following visits per predicate.

| Traversal | Visits |
| --- | ---: |
| All children | 881,241 |
| Skip children of calls named `nil?` | 875,505 |
| Exclude method definitions and their descendants | 52,717 |
| Stop at the first call node in each file | 1,708 |

As a negative control the script duplicates the first child at every
nonleaf node. In all 556,942 cases each child was smaller than its parent,
but their sum exhausted or exceeded the parent size. `repeated_child`
proves this loss of strict decrease. A traversal that duplicates a leaf
can still terminate while exceeding the original node count.
