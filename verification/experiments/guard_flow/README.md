# Type guards before an append

Consider a block that replaces a captured local and returns a flag.

    change = -> { item = "pear"; flag }
    out << item if item.is_a?(Integer) && change.call

The type at the check may differ from the type at the append. With
nested disjunctions even a callback that returns false can change the
value seen on another path.

GuardFlow.lean represents a guard as a tree of short-circuit joins. An atom
returns a boolean and a new concrete state. Its abstract counterpart
lists possible outcomes and facts. Given coverage for each atom, covers
proves coverage for the whole expression. The accepted theorem applies
a predicate to the state immediately after a successful guard, provided
every abstract true path justifies it. State can include captured
bindings. These theorems assume normal completion and do not establish
the atom contracts, dispatch, or stability after the guard.

## Replay

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/guard_flow/GuardFlow.lean)
    bundle exec ruby verification/experiments/guard_flow/replay.rb

The Ruby replay uses the two binary tree shapes, two operators at each
join and five choices at each leaf. The leaves test Integer or Symbol,
read a flag, invoke a callback that replaces the local or invoke one
that preserves it. Each of the 1,000 expressions runs with four starting
values and two flags. All values use ordinary type tests. In 112
expressions no test input appends a value.

| Handling calls | Typed expressions | Typed with observed append | Expressions with misses | Missed calls |
| --- | ---: | ---: | ---: | ---: |
| Keep facts across both | 400 | 288 | 54 | 56 |
| Drop facts across both | 272 | 176 | 0 | 0 |
| Keep only across the preserving callback | 330 | 226 | 0 | 0 |

A typed expression has a known tag on every abstract true path. A miss
means an appended value falls outside the predicted union. The model
allows both callback outcomes independently and does not exploit
correlations between reads of the same flag. The callback contracts
are supplied by construction. This is a synthetic measurement, with
no inference about the number of additional library signatures.
