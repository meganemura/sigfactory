# Selecting a write expression

A write helper takes a parser node and its optional parent. It returns
the node for an operator assignment, otherwise a truthy second child.
If that child is absent or falsey it returns the logical assignment
parent's second child, or nil without such a parent.

Assume stable parser fields, ordinary Ruby truth and symbol comparisons.
The Lean model classifies slots as nil (also absent), an AST node, another
truthy value, or false. The theorem `exact_domain` characterizes when a
successful result is a node or nil. The theorem `assignment` gives a
sufficient field contract. An operator assignment needs no child check.
Otherwise a node or nil in the second slot suffices provided a logical
parent also has a node or nil there when the first lookup yields nil.

At ddc4bde0d the two Scarp sites check for an instance variable write.
The assignment recorder checks that tag at one site and also accepts
operator assignments through its collector at the other. The local
dependency walk selects local variable writes and handles parallel
assignments separately. These checks narrow the input tags. Connecting
the tags to the field contract still requires parser guarantees.

The independent Ruby model examines a superset of those inputs, including
parallel targets and both the operator assignment and its instance variable
target. It reads raw bytes with Parser::Ruby34. The 382 library files gave
29,863 observations, counting syntax occurrences rather than executions.

| Input | Own child | Parent child | Self | Nil |
| --- | ---: | ---: | ---: | ---: |
| Instance variable write | 2,580 | 226 | 0 | 70 |
| Local variable write | 24,063 | 242 | 0 | 2,653 |
| Operator assignment to instance variable | 0 | 0 | 29 | 0 |

The script checks all 64 abstract combinations using synthetic nodes.
An unrestricted real input also demonstrates the boundary. The second
child of the send in `thing.name` is the symbol `:name`. A node input
alone cannot justify an optional node result.

Run from the repository root.

```sh
(cd verification/lean && lean -E hasSorry ../experiments/write_shapes/Shapes.lean)
bundle exec ruby verification/experiments/write_shapes/layouts.rb
bundle exec ruby verification/experiments/write_shapes/measure.rb
```

## Builder assumptions

In the default parser builder, assignable changes the tag of an identifier
or instance variable to a target tag. Assign appends the right side.
The op_assign builder places the right side second for logical assignments
and third after an operator symbol for other compound assignments. The
`forms` theorem checks these layouts assuming a one-name target and a node
right side. AST::Node freezes its children array and itself on construction.
This accounts for stable reads under the standard accessors. The argument
does not establish that every parser or custom builder uses these layouts.
