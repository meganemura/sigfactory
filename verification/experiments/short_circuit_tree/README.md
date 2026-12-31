# What does a surrounding expression need to know?

Run `bundle exec ruby verification/experiments/short_circuit_tree/compare.rb`
from the repository root with the pinned Lean toolchain installed.

Consider pure trees of local reads, nullable Boolean literals, `&&` and `||`.
All reads use one fixed environment. Two observations suffice for the three
values. A condition asks whether a value is true. A result check asks whether
it is present (anything except nil). The Lean proofs cover arbitrary trees.

For `left || right`, a true left operand returns true. Both false and nil
select the right operand. The theorem `fallback_exact` shows that the truth
bit alone exactly distinguishes the left values observable by a nil check.

For `left && right`, even a nil check can distinguish **all three** left
values. The two columns below give the result of checking for presence.

| Left | Right is nil | Right is true |
| --- | --- | --- |
| nil | no | no |
| false | yes | yes |
| true | no | yes |

The theorem `distinguish` proves these two probes separate every pair.
For example, `(b && false) && nil` returns false when b is true, while
`(b && true) && nil` returns nil. Collapsing the inner result to a presence
bit would conflate them.

## Comparison with Ruby

There are 500 methods of each shape, `(a op b) op c` and `a op (b op c)`.
Each operand independently reads one of two parameters or is true, false or
nil. The test compares the exact result for all six inputs of type
`(bool, bool?)` with the Lean observations, including repeated reads.

The columns count methods in groups containing both a method that returns
nil on some input and a method that always returns a Boolean. Each row
retains all information from the preceding row. Grouping is per shape.

| Information | Left nested | Right nested |
| --- | ---: | ---: |
| Current translator output | 432 | 448 |
| Both operators | 272 | 310 |
| Parameter identities at each read | 102 | 136 |
| First operand's literal value | 38 | 48 |
| Second operand's literal value | 0 | 0 |

The two truth literals in the final position may still share a group.
The table concerns the given sample. Its counts measure lost distinctions.
Ruby and Lean expressions
come from the same grammar. The proofs do not cover translation, effects,
reassignment or values outside the three modeled here.

## When a leaf is a call

Run `bundle exec ruby verification/experiments/short_circuit_tree/traces.rb`.
This experiment allows a fourth value, a truthy object other than true.
It assumes a valid trace of a normally returning expression. A leaf records
one evaluation, so two calls with the same spelling can have different
results. A skipped subtree contributes no observations.

`Demand.lean` proves that a Boolean result is equivalent to checking two
obligations, excluding nil and excluding other truthy objects, at the leaves
that can supply them. Both obligations start at the root. The right subtree
inherits them when reached. The left subtree of `&&` inherits only the nil
exclusion, and the left subtree of `||` only the other-object exclusion.

For both tree shapes and all four operator pairs, the test supplies every
triple from nil, false, true and a symbol. It checks the 512 Ruby results
against the leaf obligations and asks Lean to verify the validity and
result of each distinct recorded trace. Of the 256 Boolean results, 100
would fail if the same obligations were imposed on skipped operands too.
This is a result about individual executions. A static guarantee still needs
evidence covering all reachable evaluations.

## Which results are possible before execution?

Run `bundle exec ruby verification/experiments/short_circuit_tree/plans.rb`.
Give each leaf a set covering its possible results on every reachable
normal evaluation. For AND, keep the falsy left values and include the
right results only if the left can be truthy. OR reverses these roles.

In `Demand.lean`, `possible_iff` proves that the computed set consists
exactly of the results of traces consistent with these independent bounds.
The theorem `all_boolean` characterizes when every such trace returns a
Boolean. Establishing bounds for real calls is a separate obligation.

The test enumerates all 15 nonempty sets of the four values at each of
three leaves, both tree shapes and all four operator pairs. Lean agrees
with the result sets of 262,144 Ruby executions across 27,000 plans.
Of 3,384 always-Boolean plans, 1,872 would be rejected by imposing the
leaf obligations even where the leaf cannot run.

The first and last leaves can instead read the same stable local. In
1,800 such plans, independent bounds cover all results but fail to certify
4 of 264 always-Boolean plans. For example, in `(x || false) && x` with
nullable Boolean x, the last read cannot return nil when reached.
Splitting on x, using the same singleton at both reads and taking the union
restores the exact result sets in this sample. Reusing this argument for
two calls would require evidence that they return the same value.
