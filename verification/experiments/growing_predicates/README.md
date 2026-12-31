# Array predicates that append work

A block can append children to its own receiver. For example,
`nodes = [0]` followed by
`nodes.any? { |n| nodes << 1 if n == 0; n == 1 }` returns true.
Iterating over a copy while appending to the original misses the second visit.

## Finite runs

`Visit` describes a pending list, an observed trace and the final value.
Each occurrence supplies a block outcome and an ordered list of children.
After a nondecisive result the remaining siblings precede newly appended
children. A decisive result or a break ends the traversal immediately.

For any derivation, `replay` proves that the predicate fold on the observed
trace gives the same result and counts exactly its length. `queue_safe`
transfers the fold's necessary and sufficient condition for a Boolean result.
For example, a child reached only by appending can break with a non-Boolean
even when every initial root gives an ordinary value.

The relation assumes ordinary Array dispatch, only tail appends, a fixed
outcome and children per occurrence, and breaks targeting this call.
It makes no termination claim for unbounded growth. It does not establish
these assumptions for a Ruby program or cover exceptions or other exits.

## Replay

From the repository root with the pinned toolchains installed, run

```sh
ruby verification/experiments/growing_predicates/compare.rb
cd verification/lean
tmp=$(mktemp -d)
lean -E hasSorry --root=../experiments/array_predicates -o "$tmp/Fold.olean" ../experiments/array_predicates/Fold.lean
LEAN_PATH="$tmp" lean -E hasSorry ../experiments/growing_predicates/Growing.lean
```

The independent Ruby queue model matched the result and visit order of
Ruby 3.4.10 in 30,000 cases. Each of 24 four-node forests with parents
preceding children has five outcomes per node and two choices of predicate.
The snapshot control changed 4,944 results and 5,680 visit sequences.
It missed 1,648 breaks that returned a symbol. These figures describe the
synthetic grid only.
